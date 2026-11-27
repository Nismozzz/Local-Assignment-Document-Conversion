import AppKit
import SwiftUI

enum DocumentFormat: String, CaseIterable, Identifiable {
    case md, docx, pdf

    var id: String { rawValue }
    var title: String {
        switch self {
        case .md: "Markdown"
        case .docx: "Word"
        case .pdf: "PDF"
        }
    }
    var symbol: String {
        switch self {
        case .md: "text.alignleft"
        case .docx: "doc.text"
        case .pdf: "doc.richtext"
        }
    }

    init?(url: URL) {
        let ext = url.pathExtension.lowercased()
        self.init(rawValue: ext == "markdown" ? "md" : ext)
    }

    var destinations: [Self] {
        switch self {
        case .md: [.docx]
        case .docx: [.md, .pdf]
        case .pdf: [.docx, .md]
        }
    }
}

struct ConversionJob: Identifiable {
    enum Status: Equatable {
        case waiting, running, succeeded, failed

        var title: String {
            switch self {
            case .waiting: "待转换"
            case .running: "转换中"
            case .succeeded: "已完成"
            case .failed: "失败"
            }
        }
    }

    let id = UUID()
    let source: URL
    let format: DocumentFormat
    var destination: DocumentFormat
    var status = Status.waiting
    var output: URL?
    var log = ""

    init(source: URL, format: DocumentFormat) {
        self.source = source
        self.format = format
        destination = format.destinations[0]
    }
}

enum PDFEngine: String, CaseIterable, Identifiable {
    case auto, word, libreoffice

    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "自动"
        case .word: "Microsoft Word"
        case .libreoffice: "LibreOffice"
        }
    }
}

@MainActor
final class ConversionModel: ObservableObject {
    static let engines = ["Pandoc", "Microsoft Word", "docx2pdf", "LibreOffice", "Pix2Text"]

    @Published var jobs: [ConversionJob] = []
    @Published var templates: [URL]
    @Published var template: URL? {
        didSet { UserDefaults.standard.set(template?.path, forKey: "activeTemplate") }
    }
    @Published var destinationFolder: URL?
    @Published var pdfEngine: PDFEngine = .auto
    @Published var pythonPath: String {
        didSet { UserDefaults.standard.set(pythonPath, forKey: "pythonPath") }
    }
    @Published var notice: String?
    @Published private(set) var availableEngines: [String: String?] = [:]
    @Published private(set) var engineError: String?
    @Published private(set) var checking = false
    @Published private(set) var running = false
    @Published private(set) var processed = 0
    @Published private(set) var total = 0

    private var checkID = UUID()

    init() {
        let defaults = UserDefaults.standard
        let stored = defaults.stringArray(forKey: "templates") ?? []
        templates = stored.map { URL(fileURLWithPath: $0) }
        template = defaults.string(forKey: "activeTemplate").map { URL(fileURLWithPath: $0) }
        pythonPath = defaults.string(forKey: "pythonPath") ?? ""
    }

    var python: URL? { PythonBridge.interpreter(preferred: pythonPath) }

    func importFiles(_ urls: [URL]) {
        var rejected: [String] = []
        for url in urls {
            guard url.isFileURL else { continue }
            let file = url.resolvingSymlinksInPath().standardizedFileURL
            guard let format = DocumentFormat(url: file),
                  (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
                rejected.append(url.lastPathComponent)
                continue
            }
            if !jobs.contains(where: { $0.source == file }) {
                jobs.append(ConversionJob(source: file, format: format))
            }
        }
        notice = rejected.isEmpty ? nil : "无法导入：" + rejected.joined(separator: "、")
    }

    func addTemplate(_ url: URL) {
        if !templates.contains(url) {
            templates.append(url)
            UserDefaults.standard.set(templates.map(\.path), forKey: "templates")
        }
        template = url
    }

    func removeTemplate() {
        guard let template else { return }
        templates.removeAll { $0 == template }
        UserDefaults.standard.set(templates.map(\.path), forKey: "templates")
        self.template = nil
    }

    func checkEngines() async {
        let id = UUID()
        checkID = id
        checking = true
        engineError = nil
        availableEngines = [:]

        guard let python else {
            engineError = "请选择可执行的 Python 3 路径。"
            checking = false
            return
        }

        let result = await PythonBridge.run(python, ["doctor", "--json"])
        guard id == checkID else { return }
        defer { checking = false }
        if result.status == 0,
           let report = try? JSONDecoder().decode([String: String?].self, from: Data(result.output.utf8)) {
            availableEngines = report
        } else {
            engineError = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func start() async {
        guard !running else { return }
        guard let python else {
            notice = "请在引擎状态面板选择 Python。"
            return
        }
        let pending = jobs.filter { $0.status == .waiting }
        guard !pending.isEmpty else { return }
        let folder = destinationFolder
        let template = self.template
        let engine = pdfEngine
        running = true
        processed = 0
        total = pending.count
        defer { running = false }

        for job in pending {
            guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { continue }
            jobs[index].status = .running
            let target = outputURL(for: job, folder: folder)
            var args = ["convert", job.source.path, "--to", job.destination.rawValue, "--output", target.path]
            if job.destination == .docx, let template {
                args += ["--template", template.path]
            }
            if job.format == .docx, job.destination == .pdf {
                args += ["--pdf-engine", engine.rawValue]
            }

            let result = await PythonBridge.run(python, args)
            guard let updatedIndex = jobs.firstIndex(where: { $0.id == job.id }) else { continue }
            jobs[updatedIndex].log = result.output
            jobs[updatedIndex].status = result.status == 0 ? .succeeded : .failed
            jobs[updatedIndex].output = result.status == 0 ? target : nil
            processed += 1
        }
    }

    private func outputURL(for job: ConversionJob, folder: URL?) -> URL {
        let directory = folder ?? job.source.deletingLastPathComponent()
        let stem = job.source.deletingPathExtension().lastPathComponent
        var candidate = directory.appendingPathComponent(stem).appendingPathExtension(job.destination.rawValue)
        var number = 2
        while (try? FileManager.default.attributesOfItem(atPath: candidate.path)) != nil {
            candidate = directory.appendingPathComponent("\(stem) (\(number))").appendingPathExtension(job.destination.rawValue)
            number += 1
        }
        return candidate
    }
}
