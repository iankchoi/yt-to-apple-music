import Foundation
import Testing
@testable import LucyCore

@Suite struct DownloaderTests {
    let link = URL(string: "https://www.youtube.com/watch?v=CeA92xqw-QI")!
    let temp = TempFolder()
    private let settings = TestSettings()
    private var defaults: UserDefaults { settings.defaults }

    private var good: ToolResult {
        let file = temp.url.appending(path: "audio.webm")
        try! Data("x".utf8).write(to: file)
        return ToolResult(status: 0, output: "[download]  42.0% of 3MiB\n[download] 100% of 3MiB\n\(file.path)\n", errors: "")
    }
    private func bad(_ text: String) -> ToolResult { ToolResult(status: 1, output: "", errors: "ERROR: [youtube] x: \(text)\n") }
    private func downloader(_ runner: FakeRunner) -> Downloader { Downloader(tools: fakeTools, runner: runner, defaults: defaults) }

    @Test func asksForTheBestAudio() async throws {
        let good = good
        let runner = FakeRunner { _, _ in good }
        let progress = Box<[Double]>([])
        let file = try await downloader(runner).download(link, into: temp.url) { value in progress.change { $0.append(value) } }
        #expect(file.lastPathComponent == "audio.webm")
        #expect(progress.value == [0.42, 1])
        #expect(runner.calls == [.init(tool: "yt-dlp", arguments: [
            "--ignore-config", "--no-playlist", "--fixup", "never", "--newline", "-f", "bestaudio/best",
            "--js-runtimes", "deno:/t/deno", "-o", "\(temp.url.path)/audio.%(ext)s",
            "--no-simulate", "--print", "after_move:filepath", "--progress", "--", link.absoluteString,
        ])])
    }

    @Test(arguments: ["Private video. Sign in", "Video unavailable", "This video is unavailable", "Sign in to confirm your age",
                      "This video has been removed by the uploader", "The uploader has not made this video available in your country",
                      "Join this channel to get access to members-only content"])
    func unavailableVideosAreNotRetried(_ text: String) async {
        let runner = FakeRunner { [bad] _, _ in bad(text) }
        await #expect(throws: LucyError.videoUnavailable) { try await downloader(runner).download(link, into: temp.url) { _ in } }
        #expect(runner.calls.count == 1)
    }

    @Test(arguments: ["Failed to resolve 'www.youtube.com'", "Unable to connect to proxy", "Network is unreachable"])
    func noConnectionIsOffline(_ text: String) async {
        let runner = FakeRunner { [bad] _, _ in bad(text) }
        await #expect(throws: LucyError.offline) { try await downloader(runner).download(link, into: temp.url) { _ in } }
        #expect(runner.calls.count == 1)
    }

    @Test func otherFailuresUpdateThenTryOnceMore() async throws {
        let good = good
        let runner = FakeRunner { [bad] call, index in
            index == 0 ? bad("Requested format is not available") : index < 3 ? ToolResult(status: 0, output: "", errors: "") : good
        }
        _ = try await downloader(runner).download(link, into: temp.url) { _ in }
        #expect(runner.calls.count == 4)
        #expect(runner.calls[1].arguments == ["--ignore-config", "-U"])
        #expect(runner.calls[2].arguments == ["--version"])
        #expect(runner.calls[3] == runner.calls[0])
    }

    @Test func secondFailureIsReported() async {
        let runner = FakeRunner { [bad] _, _ in bad("HTTP Error 403: Forbidden") }
        await #expect { try await downloader(runner).download(link, into: temp.url) { _ in } } throws: {
            if case LucyError.downloadFailed(let why) = $0 { why.contains("403") } else { false }
        }
        #expect(runner.calls.count == 4)
    }

    @Test func brokenDownloaderIsReplacedByTheIncludedOne() async throws {
        let copy = temp.url.appending(path: "copy"), included = temp.url.appending(path: "included")
        try Data("broken".utf8).write(to: copy)
        try Data("works".utf8).write(to: included)
        var tools = fakeTools
        tools.ytDlp = copy
        tools.includedYtDlp = included
        let good = good
        let runner = FakeRunner { _, _ in
            guard try String(contentsOf: copy, encoding: .utf8) == "works" else { throw CocoaError(.executableNotLoadable) }
            return good
        }
        _ = try await Downloader(tools: tools, runner: runner, defaults: defaults).download(link, into: temp.url) { _ in }
        #expect(FileManager.default.isExecutableFile(atPath: copy.path))
    }

    @Test func workingDownloaderIsNotReplaced() async throws {
        let copy = temp.url.appending(path: "copy"), included = temp.url.appending(path: "included")
        try Data("newer".utf8).write(to: copy)
        try Data("older".utf8).write(to: included)
        var tools = fakeTools
        tools.ytDlp = copy
        tools.includedYtDlp = included
        let runner = FakeRunner { [bad] call, _ in
            call.arguments == ["--version"] ? ToolResult(status: 0, output: "2027.01.01", errors: "") : bad("HTTP Error 403")
        }
        _ = try? await Downloader(tools: tools, runner: runner, defaults: defaults).download(link, into: temp.url) { _ in }
        #expect(try String(contentsOf: copy, encoding: .utf8) == "newer")
    }

    @Test func temporaryLimitIsNotAPrivateVideo() async {
        let runner = FakeRunner { [bad] _, _ in bad("Video unavailable. This content isn't available, try again later. The current session has been rate-limited by YouTube") }
        await #expect { try await downloader(runner).download(link, into: temp.url) { _ in } } throws: {
            if case LucyError.downloadFailed = $0 { true } else { false }
        }
    }

    @Test func missingFileIsAFailure() async {
        let runner = FakeRunner { _, _ in ToolResult(status: 0, output: "/no/such/file\n", errors: "") }
        await #expect { try await downloader(runner).download(link, into: temp.url) { _ in } } throws: {
            if case LucyError.downloadFailed = $0 { true } else { false }
        }
    }

    @Test func cancellingIsNotAnError() async {
        let runner = FakeRunner { _, _ in throw CancellationError() }
        await #expect(throws: CancellationError.self) { try await downloader(runner).download(link, into: temp.url) { _ in } }
        #expect(runner.calls.count == 1)
    }

    @Test func updatesAtMostOnceADay() async {
        let runner = FakeRunner { [bad] _, _ in bad("no update for you") }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        await downloader(runner).updateIfDue(now: now)
        await downloader(runner).updateIfDue(now: now + 23 * 3600)
        #expect(runner.calls.count == 1)
        await downloader(runner).updateIfDue(now: now + 25 * 3600)
        #expect(runner.calls.count == 2)
    }
}
