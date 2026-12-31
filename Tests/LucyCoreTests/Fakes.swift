import Foundation
@testable import LucyCore

/// Stands in for real programs: remembers what it was asked to run and answers from a script.
final class FakeRunner: ToolRunning, @unchecked Sendable {
    struct Call: Equatable { var tool: String; var arguments: [String] }
    private let lock = NSLock()
    private var _calls: [Call] = []
    var calls: [Call] { lock.withLock { _calls } }
    let answer: @Sendable (Call, Int) throws -> ToolResult

    /// `answer` gets the call and how many came before it.
    init(_ answer: @escaping @Sendable (Call, Int) throws -> ToolResult) { self.answer = answer }

    func run(_ tool: URL, _ arguments: [String], onLine: (@Sendable (String) -> Void)?) async throws -> ToolResult {
        let call = Call(tool: tool.lastPathComponent, arguments: arguments)
        let index = lock.withLock { _calls.append(call); return _calls.count - 1 }
        let result = try answer(call, index)
        for line in result.output.split(separator: "\n") { onLine?(String(line)) }
        return result
    }
}

let fakeTools = Tools(ytDlp: URL(filePath: "/t/yt-dlp"), deno: URL(filePath: "/t/deno"), ffmpeg: URL(filePath: "/t/ffmpeg"),
                      includedYtDlp: URL(filePath: "/t/included"))

/// A folder that is removed when the test finishes with it.
final class TempFolder {
    let url: URL
    init() {
        url = FileManager.default.temporaryDirectory.appending(path: "lucy-test-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }
    var names: [String] { (try? FileManager.default.contentsOfDirectory(atPath: url.path))?.sorted() ?? [] }
}

final class Box<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value { lock.withLock { stored } }
    func change(_ body: (inout Value) -> Void) { lock.withLock { body(&stored) } }
}

/// Settings kept in the temporary folder, not in the user's preferences, and removed afterwards.
final class TestSettings: @unchecked Sendable {
    private let name = FileManager.default.temporaryDirectory.appending(path: "lucy-test-\(UUID().uuidString)").path
    let defaults: UserDefaults
    init() { defaults = UserDefaults(suiteName: name)! }
    deinit {
        defaults.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(atPath: name + ".plist")
    }
}
