import Foundation

public struct ToolResult: Sendable {
    public var status: Int32
    public var output: String
    public var errors: String
}

public protocol ToolRunning: Sendable {
    /// Runs a program. `onLine` gets each line of normal output as it arrives.
    func run(_ tool: URL, _ arguments: [String], onLine: (@Sendable (String) -> Void)?) async throws -> ToolResult
}

public struct ToolRunner: ToolRunning {
    public init() {}

    public func run(_ tool: URL, _ arguments: [String], onLine: (@Sendable (String) -> Void)?) async throws -> ToolResult {
        let run = Run(tool, arguments, onLine)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { run.start($0) }
        } onCancel: {
            run.cancel()
        }
    }
}

/// One running program. It is finished when it has exited and both outputs have been read to the end.
private final class Run: @unchecked Sendable {
    private let process = Process()
    private let outputPipe = Pipe()
    private let errorPipe = Pipe()
    private let onLine: (@Sendable (String) -> Void)?
    private let lock = NSRecursiveLock()

    private var continuation: CheckedContinuation<ToolResult, Error>?
    private var output = Data()
    private var errors = Data()
    private var lineStart = 0
    private var waitingFor = 3
    private var isCancelled = false

    init(_ tool: URL, _ arguments: [String], _ onLine: (@Sendable (String) -> Void)?) {
        self.onLine = onLine
        process.executableURL = tool
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = outputPipe
        process.standardError = errorPipe
    }

    func start(_ continuation: CheckedContinuation<ToolResult, Error>) {
        lock.lock(); defer { lock.unlock() }
        self.continuation = continuation
        if isCancelled { return finish(.failure(CancellationError())) }

        outputPipe.fileHandleForReading.readabilityHandler = { [self] handle in read(handle) { data in
            output.append(data)
            sendLines(atEnd: data.isEmpty)
        } }
        errorPipe.fileHandleForReading.readabilityHandler = { [self] handle in read(handle) { errors.append($0) } }
        process.terminationHandler = { [self] _ in
            lock.lock(); defer { lock.unlock() }
            // A stopped program's own helpers may still hold the pipes open, so don't wait for those.
            if isCancelled { finish(.failure(CancellationError())) } else { partDone() }
        }
        do { try process.run() } catch { finish(.failure(error)) }
    }

    func cancel() {
        lock.lock(); defer { lock.unlock() }
        isCancelled = true
        guard process.isRunning else { return finish(.failure(CancellationError())) }
        process.terminate()
        DispatchQueue.global().asyncAfter(deadline: .now() + 3) { [process] in
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }

    private func read(_ handle: FileHandle, _ use: (Data) -> Void) {
        let data = handle.availableData
        lock.lock(); defer { lock.unlock() }
        guard continuation != nil else { return }
        use(data)
        if data.isEmpty {
            handle.readabilityHandler = nil
            partDone()
        }
    }

    private func sendLines(atEnd: Bool) {
        guard let onLine else { return }
        while let end = output[lineStart...].firstIndex(of: UInt8(ascii: "\n")) {
            onLine(String(decoding: output[lineStart..<end], as: UTF8.self))
            lineStart = end + 1
        }
        if atEnd, lineStart < output.count { onLine(String(decoding: output[lineStart...], as: UTF8.self)) }
    }

    private func partDone() {
        waitingFor -= 1
        guard waitingFor == 0 else { return }
        finish(.success(ToolResult(status: process.terminationStatus,
                                   output: String(decoding: output, as: UTF8.self),
                                   errors: String(decoding: errors, as: UTF8.self))))
    }

    private func finish(_ result: Result<ToolResult, Error>) {
        outputPipe.fileHandleForReading.readabilityHandler = nil
        errorPipe.fileHandleForReading.readabilityHandler = nil
        continuation?.resume(with: result)
        continuation = nil
    }
}

/// Where the included programs are.
public struct Tools: Sendable {
    public var ytDlp, deno, ffmpeg: URL
    /// The downloader inside Lucy, in case the copy that updates itself breaks.
    var includedYtDlp: URL?

    public static func installed() throws -> Tools {
        let inApp = Bundle.main.resourceURL?.appending(path: "tools")
        let included = inApp.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
            ?? URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "build/tools")
        return try prepare(included: included, support: URL.applicationSupportDirectory.appending(path: "Lucy"))
    }

    /// The downloader runs from a copy, because it updates itself and an app shouldn't change its own contents.
    static func prepare(included: URL, support: URL) throws -> Tools {
        let manager = FileManager.default
        let source = included.appending(path: "yt-dlp"), copy = support.appending(path: "yt-dlp")
        let version = try String(contentsOf: included.appending(path: "yt-dlp.version"), encoding: .utf8)
        let note = support.appending(path: "yt-dlp.version")

        // The note says which included version was last dealt with, so the slow check only follows a new Lucy.
        let isNew = (try? String(contentsOf: note, encoding: .utf8)) != version
        if !manager.isExecutableFile(atPath: copy.path) || (isNew && (versionOf(copy) ?? "") < version) {
            try install(source, as: copy)
        }
        if isNew { try Data(version.utf8).write(to: note) }
        return Tools(ytDlp: copy, deno: included.appending(path: "deno"), ffmpeg: included.appending(path: "ffmpeg"), includedYtDlp: source)
    }

    static func install(_ source: URL, as copy: URL) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
        let waiting = copy.appendingPathExtension("copying")
        try? manager.removeItem(at: waiting)
        try manager.copyItem(at: source, to: waiting)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: waiting.path)
        removexattr(waiting.path, "com.apple.quarantine", 0)
        guard rename(waiting.path, copy.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func versionOf(_ tool: URL) -> String? {
        let process = Process(), pipe = Pipe()
        process.executableURL = tool
        process.arguments = ["--version"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
