import Foundation

public struct SongDetails: Equatable, Sendable {
    public var song, artist, album: String

    public init(song: String, artist: String, album: String) {
        self.song = song
        self.artist = artist
        self.album = album
    }
}

/// Makes the mp3 and writes the details and cover into it with ffmpeg.
public struct Converter: Sendable {
    private let tools: Tools
    private let runner: ToolRunning

    public init(tools: Tools, runner: ToolRunning) {
        self.tools = tools
        self.runner = runner
    }

    public func makeMP3(from audio: URL, cover: Data, details: SongDetails, in folder: URL) async throws -> URL {
        let picture = folder.appending(path: "cover.jpg"), song = folder.appending(path: "song.mp3")
        do { try cover.write(to: picture) } catch { throw LucyError.cantSave(error.localizedDescription) }

        let result: ToolResult
        do {
            result = try await runner.run(tools.ffmpeg, [
                "-y", "-loglevel", "error", "-nostdin", "-i", audio.path, "-i", picture.path,
                "-map", "0:a:0", "-map", "1:v:0", "-map_metadata", "-1", "-c:a", "libmp3lame", "-q:a", "2",
                "-c:v", "copy", "-disposition:v:0", "attached_pic", "-id3v2_version", "3",
                "-metadata", "title=\(details.song)", "-metadata", "artist=\(details.artist)", "-metadata", "album=\(details.album)",
                "-metadata:s:v:0", "title=Cover", "-metadata:s:v:0", "comment=Cover (front)", song.path,
            ], onLine: nil)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LucyError.downloadFailed(error.localizedDescription)
        }
        guard result.status == 0 else {
            throw result.errors.contains("No space left") ? LucyError.cantSave(result.errors) : .downloadFailed(result.errors)
        }
        return song
    }
}
