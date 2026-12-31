import Foundation
import Testing
@testable import LucyCore

struct FakeMusic: MusicAdding {
    let added = Box<[URL]>([])
    func add(_ file: URL) async throws { added.change { $0.append(file) } }
}

@Suite struct SongAdderTests {
    let temp = TempFolder()
    let link = URL(string: "https://www.youtube.com/watch?v=CeA92xqw-QI")!
    let details = SongDetails(song: "Camp", artist: "SZA", album: "Unreleased")
    let music = FakeMusic()
    var saved: URL { temp.url.appending(path: "Lucy") }
    var work: URL { temp.url.appending(path: "work") }

    /// Behaves like yt-dlp and ffmpeg: writes the files they would write.
    private func runner(converting: @escaping @Sendable () throws -> Void = {}) -> FakeRunner {
        FakeRunner { call, _ in
            if call.tool == "yt-dlp" {
                let pattern = call.arguments[call.arguments.firstIndex(of: "-o")! + 1]
                let file = pattern.replacingOccurrences(of: "%(ext)s", with: "webm")
                try Data("audio".utf8).write(to: URL(filePath: file))
                return ToolResult(status: 0, output: "[download] 50.0% of 1MiB\n\(file)\n", errors: "")
            }
            try Data("half".utf8).write(to: URL(filePath: call.arguments.last!))
            try converting()
            try Data("whole song".utf8).write(to: URL(filePath: call.arguments.last!))
            return ToolResult(status: 0, output: "", errors: "")
        }
    }
    private func adder(_ runner: FakeRunner) -> SongAdder {
        SongAdder(downloader: Downloader(tools: fakeTools, runner: runner, defaults: UserDefaults(suiteName: "lucy-test-\(UUID().uuidString)")!),
                  converter: Converter(tools: fakeTools, runner: runner), files: SongFiles(folder: saved), music: music, workFolder: work)
    }
    private func leftovers() -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: work.path)) ?? [] }
    private func songs() -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: saved.path)) ?? [] }

    @Test func makesOneFinishedFile() async throws {
        let stages = Box<[AddStage]>([])
        let file = try await adder(runner()).makeFile(link: link, details: details, cover: Data([1])) { stage in stages.change { $0.append(stage) } }
        #expect(stages.value == [.downloading(0), .downloading(0.5), .converting])
        #expect(songs() == ["SZA - Camp.mp3"])
        #expect(try String(contentsOf: file, encoding: .utf8) == "whole song")
        #expect(leftovers().isEmpty)
        #expect(music.added.value.isEmpty)
    }

    @Test func failureLeavesNothingBehind() async {
        let runner = runner { throw LucyError.downloadFailed("broken") }
        await #expect(throws: LucyError.self) { try await adder(runner).makeFile(link: link, details: details, cover: Data([1])) { _ in } }
        #expect(songs().isEmpty)
        #expect(leftovers().isEmpty)
    }

    @Test func cancellingLeavesNothingBehind() async {
        let runner = runner { throw CancellationError() }
        await #expect(throws: CancellationError.self) { try await adder(runner).makeFile(link: link, details: details, cover: Data([1])) { _ in } }
        #expect(songs().isEmpty)
        #expect(leftovers().isEmpty)
    }

    @Test func cancellingJustAfterConvertingSavesNothing() async {
        let runner = runner { withUnsafeCurrentTask { $0?.cancel() } }
        let task = Task { try await adder(runner).makeFile(link: link, details: details, cover: Data([1])) { _ in } }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(songs().isEmpty)
    }

    @Test func addingToMusicOnlyTouchesMusic() async throws {
        let runner = runner()
        let file = saved.appending(path: "SZA - Camp.mp3")
        try await adder(runner).addToMusic(file)
        #expect(music.added.value == [file])
        #expect(runner.calls.isEmpty)
    }

    /// Really downloads and converts, but never touches Apple Music. Run with LUCY_REAL_LINK=<YouTube link>.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["LUCY_REAL_LINK"] != nil))
    func realDownload() async throws {
        let link = try #require(YouTubeLink.normalize(ProcessInfo.processInfo.environment["LUCY_REAL_LINK"]!))
        let included = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../build/tools").standardizedFileURL
        let tools = try Tools.prepare(included: included, support: temp.url.appending(path: "support")), runner = ToolRunner()
        let adder = SongAdder(downloader: Downloader(tools: tools, runner: runner, defaults: UserDefaults(suiteName: "lucy-test-real")!),
                              converter: Converter(tools: tools, runner: runner), files: SongFiles(folder: saved), music: music, workFolder: work)
        let title = try await WebLookup().videoTitle(for: link)
        let guess = await TitleReader.read(title) { await WebLookup().artistNames(matching: $0) }
        let stages = Box<[AddStage]>([])
        let file = try await adder.makeFile(link: link, details: SongDetails(song: guess.song, artist: guess.artist, album: "Test"),
                                            cover: picture(300, 300, as: .jpeg)) { stage in stages.change { $0.append(stage) } }
        let size = try #require(try file.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        print("REAL:", title, "->", guess, file.lastPathComponent, size, "bytes,", stages.value.count, "progress reports")
        #expect(size > 100_000)
        #expect(leftovers().isEmpty)
    }
}
