import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ConverterView: View {
    @ObservedObject var model: ConversionModel
    @State private var dropTargeted = false
    @State private var logJob: ConversionJob?
    @State private var showsEngines = false
    @State private var showsSetup = false

    private var hasWaiting: Bool { model.jobs.contains { $0.status == .waiting } }
    private var hasCompleted: Bool { model.jobs.contains { $0.status == .succeeded || $0.status == .failed } }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 26)
                .padding(.vertical, 18)
            Divider()
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 16) {
                    dropZone
                    queue
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Divider()
                ScrollView {
                    inspector.padding(22)
                }
                .frame(width: 280)
                .background(.quaternary.opacity(0.36))
            }
            Divider()
            footer
                .padding(.horizontal, 24)
                .padding(.vertical, 13)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task { await model.checkEngines() }
        .sheet(item: $logJob) { job in
            VStack(alignment: .leading, spacing: 14) {
                Text(job.source.lastPathComponent).font(.headline)
                ScrollView {
                    Text(job.log.isEmpty ? job.status.title : job.log)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider()
                HStack {
                    Spacer()
                    Button("关闭") { logJob = nil }.keyboardShortcut(.cancelAction)
                }
            }
            .padding(20)
            .frame(width: 640, height: 370)
        }
        .sheet(isPresented: $showsEngines) { enginePanel }
    }

    private var header: some View {
        HStack(spacing: 13) {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 42, height: 42)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                Text("本地文档转换")
                    .font(.system(size: 23, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("Markdown、Word 与 PDF")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: { showsEngines = true }) {
                Label("引擎状态", systemImage: "cpu")
            }
        }
    }

    private var dropZone: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 25, weight: .light))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("将文件拖到这里")
                .font(.headline)
            Button("选择文件…", action: chooseFiles)
                .keyboardShortcut("o", modifiers: .command)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, minHeight: 121)
        .background(Color.accentColor.opacity(dropTargeted ? 0.16 : 0.045), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.accentColor.opacity(dropTargeted ? 0.85 : 0.29), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $dropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in model.importFiles([url]) }
                }
            }
            return !providers.isEmpty
        }
    }

    private var queue: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("转换队列").font(.headline)
                if !model.jobs.isEmpty {
                    Text("\(model.jobs.count) 个文件").foregroundStyle(.secondary)
                }
                Spacer()
                if hasCompleted {
                    Button("清除已处理") {
                        model.jobs.removeAll { $0.status == .succeeded || $0.status == .failed }
                    }
                    .buttonStyle(.borderless)
                    .disabled(model.running)
                }
            }
            if model.jobs.isEmpty {
                Text("导入文件后可为每个文件选择目标格式。")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach($model.jobs) { $job in
                            jobRow($job)
                            Divider()
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private func jobRow(_ binding: Binding<ConversionJob>) -> some View {
        let job = binding.wrappedValue
        return HStack(spacing: 11) {
            Image(systemName: job.format.symbol)
                .foregroundStyle(Color.accentColor)
                .font(.system(size: 17))
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(job.source.lastPathComponent)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .fontWeight(.medium)
                Text(job.source.deletingLastPathComponent().path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(job.source.path)

            Picker("目标格式", selection: binding.destination) {
                ForEach(job.format.destinations) { format in
                    Text(format.title).tag(format)
                }
            }
            .labelsHidden()
            .frame(width: 107)
            .disabled(model.running || job.status != .waiting || job.format.destinations.count == 1)
            .accessibilityLabel("目标格式")

            HStack(spacing: 4) {
                if job.status == .running {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                }
                Text(job.status.title)
                    .foregroundStyle(statusColor(job.status))
                    .font(.caption)
            }
            .frame(width: 63, alignment: .trailing)

            HStack(spacing: 9) {
                if let output = job.output {
                    iconButton("在 Finder 中显示", "folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([output])
                    }
                }
                if job.status == .succeeded || job.status == .failed {
                    iconButton("查看转换日志", "list.bullet.rectangle") {
                        logJob = job
                    }
                }
                if job.status == .failed {
                    iconButton("重新加入队列", "arrow.clockwise") {
                        binding.wrappedValue.status = .waiting
                    }
                    .disabled(model.running)
                }
                if job.status == .waiting {
                    iconButton("移除文件", "xmark") {
                        model.jobs.removeAll { $0.id == job.id }
                    }
                    .disabled(model.running)
                }
            }
            .frame(width: 42, alignment: .trailing)
        }
        .padding(.vertical, 10)
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("输出设置").font(.headline)
            VStack(alignment: .leading, spacing: 8) {
                Text("保存位置").fontWeight(.medium)
                Text(model.destinationFolder?.path ?? "与原文件相同")
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .allowsTightening(true)
                    .help(model.destinationFolder?.path ?? "与原文件相同")
                HStack {
                    Button("选择文件夹…", action: chooseFolder)
                    if model.destinationFolder != nil {
                        Button("恢复默认") { model.destinationFolder = nil }
                            .buttonStyle(.borderless)
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Word 模板").fontWeight(.medium)
                Picker("Word 模板", selection: $model.template) {
                    Text("默认作业模板").tag(nil as URL?)
                    ForEach(model.templates, id: \.self) { template in
                        Text(template.lastPathComponent).tag(Optional(template))
                    }
                }
                .labelsHidden()
                HStack {
                    Button("导入模板…", action: chooseTemplate)
                    if model.template != nil {
                        Button("移除模板") { model.removeTemplate() }
                            .buttonStyle(.borderless)
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Word 导出 PDF").fontWeight(.medium)
                Picker("PDF 导出引擎", selection: $model.pdfEngine) {
                    ForEach(PDFEngine.allCases) { engine in
                        Text(engine.title).tag(engine)
                    }
                }
                .labelsHidden()
            }
        }
        .controlSize(.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(model.running)
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if model.running {
                ProgressView(value: Double(model.processed), total: Double(max(model.total, 1)))
                    .frame(width: 150)
                    .accessibilityLabel("批次进度")
                Text("已处理 \(model.processed) / \(model.total)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else if let notice = model.notice {
                Text(notice).foregroundStyle(.secondary).lineLimit(1).help(notice)
            } else if model.total > 0 {
                Text("本批次已处理 \(model.processed) 个文件")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await model.start() }
            } label: {
                Label("开始转换", systemImage: "arrow.left.arrow.right")
                    .padding(.horizontal, 8)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(!hasWaiting || model.running)
        }
    }

    private var enginePanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("引擎状态").font(.title2.weight(.semibold))
                Spacer()
                Button {
                    Task { await model.checkEngines() }
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .disabled(model.checking)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Python 解释器").fontWeight(.medium)
                Text(model.python?.path ?? "未找到")
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                HStack {
                    Button("选择 Python…", action: choosePython)
                    if !model.pythonPath.isEmpty {
                        Button("自动检测") {
                            model.pythonPath = ""
                            Task { await model.checkEngines() }
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            Divider()
            if model.checking {
                ProgressView().controlSize(.small)
            } else if let error = model.engineError {
                ScrollView {
                    Text(error).textSelection(.enabled).foregroundStyle(.red)
                }
                .frame(maxHeight: 180)
            } else {
                ForEach(ConversionModel.engines, id: \.self) { name in
                    let details = model.availableEngines[name] ?? nil
                    HStack(alignment: .top, spacing: 9) {
                        Image(systemName: details == nil ? "minus.circle" : "checkmark.circle.fill")
                            .foregroundStyle(details == nil ? Color.secondary : Color.green)
                            .accessibilityHidden(true)
                        Text(name).fontWeight(.medium).frame(width: 116, alignment: .leading)
                        Text(details ?? "未找到")
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
            Divider()
            if showsSetup {
                ScrollView {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("在终端进入项目目录并创建 Python 环境，完成后回到应用刷新。")
                        Text("""
                        python3.12 -m venv .venv
                        source .venv/bin/activate
                        python -m pip install pypandoc_binary docx2pdf==0.1.8
                        python -m pip install -r requirements-ocr.txt
                        python 1.py prepare-ocr
                        """)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        Text("需要 LibreOffice 时可运行 brew install --cask libreoffice。Word 请求自动化权限时，可在系统设置的「隐私与安全性」中授权。")
                            .foregroundStyle(.secondary)
                        Button("打开自动化设置") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 180)
            }
            HStack {
                Button(showsSetup ? "收起安装指引" : "安装指引") { showsSetup.toggle() }
                Spacer()
                Button("完成") { showsEngines = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 570, alignment: .leading)
    }

    private func statusColor(_ status: ConversionJob.Status) -> Color {
        switch status {
        case .waiting: .secondary
        case .running: .accentColor
        case .succeeded: .green
        case .failed: .red
        }
    }

    private func iconButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 15)
        }
        .buttonStyle(.borderless)
        .help(title)
        .accessibilityLabel(title)
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [UTType(filenameExtension: "md"), UTType(filenameExtension: "markdown"),
                                     UTType(filenameExtension: "docx"), .pdf].compactMap { $0 }
        if panel.runModal() == .OK { model.importFiles(panel.urls) }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = model.destinationFolder
        if panel.runModal() == .OK { model.destinationFolder = panel.url }
    }

    private func chooseTemplate() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "docx")].compactMap { $0 }
        if panel.runModal() == .OK, let url = panel.url {
            model.addTemplate(url)
        }
    }

    private func choosePython() {
        let panel = NSOpenPanel()
        panel.showsHiddenFiles = true
        panel.resolvesAliases = false
        panel.directoryURL = model.python?.deletingLastPathComponent()
        panel.message = "选择项目 .venv/bin/python，或已安装所需引擎的 Python 解释器。"
        if panel.runModal() == .OK, let url = panel.url {
            model.pythonPath = url.path
            Task { await model.checkEngines() }
        }
    }

}
