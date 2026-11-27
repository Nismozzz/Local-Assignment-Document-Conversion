import Foundation

struct CommandResult: Sendable {
    let status: Int32
    let output: String
}

enum PythonBridge {
    static func interpreter(preferred: String) -> URL? {
        let fm = FileManager.default
        if !preferred.isEmpty {
            return fm.isExecutableFile(atPath: preferred) ? URL(fileURLWithPath: preferred) : nil
        }

        let env = ProcessInfo.processInfo.environment
        let project = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        var candidates = [
            env["DOCUMENT_CONVERTER_PYTHON"],
            project.appendingPathComponent(".venv/bin/python").path
        ].compactMap { $0 }
        if let venv = env["VIRTUAL_ENV"] {
            candidates.append(venv + "/bin/python")
        }
        candidates += ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
        return candidates.first(where: fm.isExecutableFile(atPath:)).map { URL(fileURLWithPath: $0) }
    }

    static func run(_ interpreter: URL, _ arguments: [String]) async -> CommandResult {
        guard let script = Bundle.main.url(forResource: "1", withExtension: "py", subdirectory: "Converter") else {
            return CommandResult(status: 1, output: "应用资源缺少转换脚本。请重新构建应用。")
        }
        return await Task.detached(priority: .userInitiated) {
            let process = Process()
            let output = Pipe()
            process.executableURL = interpreter
            process.arguments = [script.path] + arguments
            process.standardOutput = output
            process.standardError = output
            process.standardInput = FileHandle.nullDevice
            process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = (env["PATH"] ?? "") + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
            env["PYTHONUNBUFFERED"] = "1"
            env["PYTHONDONTWRITEBYTECODE"] = "1"
            process.environment = env
            do {
                try process.run()
                output.fileHandleForWriting.closeFile()
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                return CommandResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
            } catch {
                return CommandResult(status: 1, output: "无法运行 Python。\n" + error.localizedDescription)
            }
        }.value
    }
}
