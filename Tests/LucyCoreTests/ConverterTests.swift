import AVFoundation
import Foundation
import Testing
@testable import LucyCore

private let packageFolder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let realFFmpeg = packageFolder.appending(path: "build/tools/ffmpeg")

@Suite struct ConverterTests {
    let temp = TempFolder()
    let details = SongDetails(song: "Can't \"Stop\" 🎧 é", artist: "A; B", album: "Unreleased")

    @Test func detailsAreSeparateArguments() async throws {
        let runner = FakeRunner { _, _ in ToolResult(status: 0, output: "", errors: "") }
        let audio = temp.url.appending(path: "audio.webm")
        let file = try await Converter(tools: fakeTools, runner: runner).makeMP3(from: audio, cover: Data([1]), details: details, in: temp.url)
        #expect(runner.calls.count == 1)
        #expect(runner.calls[0] == .init(tool: "ffmpeg", arguments: [
            "-y", "-loglevel", "error", "-nostdin", "-i", audio.path, "-i", temp.url.appending(path: "cover.jpg").path,
            "-map", "0:a:0", "-map", "1:v:0", "-map_metadata", "-1", "-c:a", "libmp3lame", "-q:a", "2",
            "-c:v", "copy", "-disposition:v:0", "attached_pic", "-id3v2_version", "3",
            "-metadata", "title=Can't \"Stop\" 🎧 é", "-metadata", "artist=A; B", "-metadata", "album=Unreleased",
            "-metadata:s:v:0", "title=Cover", "-metadata:s:v:0", "comment=Cover (front)", file.path,
        ]))
    }

    @Test func fullDiskSaysItCantSave() async {
        let runner = FakeRunner { _, _ in ToolResult(status: 1, output: "", errors: "No space left on device") }
        await #expect(throws: LucyError.cantSave("No space left on device")) {
            try await Converter(tools: fakeTools, runner: runner).makeMP3(from: temp.url, cover: Data(), details: details, in: temp.url)
        }
    }

    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: realFFmpeg.path), "run scripts/build-tools.sh first"))
    func realSongKeepsEveryDetail() async throws {
        var tools = fakeTools
        tools.ffmpeg = realFFmpeg
        let tone = packageFolder.appending(path: "Tests/LucyCoreTests/Fixtures/tone.m4a")
        let picture = try CoverImage(data: picture(200, 200))
        let long = String(repeating: "é/", count: 150)
        for song in [details.song, long, "=;\\#", "-y"] {
            let file = try await Converter(tools: tools, runner: ToolRunner()).makeMP3(
                from: tone, cover: picture.jpeg(crop: picture.centeredSquare),
                details: SongDetails(song: song, artist: "A; B", album: "Unreleased"), in: temp.url)
            let asset = AVURLAsset(url: file)
            let tags = try await asset.load(.commonMetadata)
            func text(_ id: AVMetadataIdentifier) async throws -> [String?] {
                var found: [String?] = []
                for item in AVMetadataItem.metadataItems(from: tags, filteredByIdentifier: id) { found.append(try await item.load(.stringValue)) }
                return found
            }
            #expect(try await text(.commonIdentifierTitle) == [song])
            #expect(try await text(.commonIdentifierArtist) == ["A; B"])
            #expect(try await text(.commonIdentifierAlbumName) == ["Unreleased"])
            let covers = AVMetadataItem.metadataItems(from: tags, filteredByIdentifier: .commonIdentifierArtwork)
            #expect(covers.count == 1)
            #expect(try await CoverImage(data: covers[0].load(.dataValue)!).pixelSize.width == 200)
            #expect(try await asset.load(.duration).seconds > 0.9)
        }
    }
}
