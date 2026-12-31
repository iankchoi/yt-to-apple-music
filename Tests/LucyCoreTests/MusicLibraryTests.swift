import Foundation
import Testing
@testable import LucyCore

@Suite struct MusicLibraryTests {
    let file = URL(filePath: "/Users/me/Music/Lucy/A - \"B\" & C's.mp3")

    @Test func pathIsAnArgumentNotPartOfTheScript() async throws {
        let runner = FakeRunner { _, _ in ToolResult(status: 0, output: "A768FD1095AB051A\n", errors: "") }
        try await MusicLibrary(runner: runner).add(file)
        #expect(runner.calls == [.init(tool: "osascript", arguments: [
            "-e", "on run argv",
            "-e", "set songFile to POSIX file (item 1 of argv)",
            "-e", "tell application \"Music\" to return persistent ID of (add songFile)",
            "-e", "end run", file.path,
        ])])
    }

    @Test func deniedAccessSaysSo() async {
        let runner = FakeRunner { _, _ in
            ToolResult(status: 1, output: "", errors: "execution error: Not authorized to send Apple events to Music. (-1743)")
        }
        await #expect(throws: LucyError.musicNotAllowed) { try await MusicLibrary(runner: runner).add(file) }
    }

    @Test(arguments: [(1, ""), (0, ""), (0, "\n"), (0, "missing value\n")])
    func anythingButATrackIsARefusal(_ status: Int, _ output: String) async {
        let runner = FakeRunner { _, _ in ToolResult(status: Int32(status), output: output, errors: "") }
        await #expect(throws: LucyError.musicRefused(file)) { try await MusicLibrary(runner: runner).add(file) }
    }

    /// Asks the real Music app to add a text file, which it can't, so the library never changes.
    /// "No result" means Music understood the request. Run with LUCY_REAL_MUSIC=1.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["LUCY_REAL_MUSIC"] != nil))
    func realMusicUnderstandsTheRequest() async throws {
        let temp = TempFolder(), text = temp.url.appending(path: "not a song.txt")
        try Data("hello".utf8).write(to: text)
        let errors = Box("")
        struct Watching: ToolRunning {
            let errors: Box<String>
            func run(_ tool: URL, _ arguments: [String], onLine: (@Sendable (String) -> Void)?) async throws -> ToolResult {
                let result = try await ToolRunner().run(tool, arguments, onLine: onLine)
                errors.change { $0 = result.errors }
                return result
            }
        }
        await #expect(throws: LucyError.musicRefused(text)) { try await MusicLibrary(runner: Watching(errors: errors)).add(text) }
        #expect(errors.value.contains("-2763"))
    }
}
