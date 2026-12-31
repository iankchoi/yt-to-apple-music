import Foundation

public protocol MusicAdding: Sendable {
    func add(_ file: URL) async throws
}

/// Adds a file to the Music app's library.
public struct MusicLibrary: MusicAdding {
    private let runner: ToolRunning

    public init(runner: ToolRunning) { self.runner = runner }

    public func add(_ file: URL) async throws {
        let result: ToolResult
        do {
            result = try await runner.run(URL(filePath: "/usr/bin/osascript"), [
                "-e", "on run argv",
                "-e", "set song to POSIX file (item 1 of argv)",
                "-e", "tell application \"Music\" to return persistent ID of (add song)",
                "-e", "end run", file.path,
            ], onLine: nil)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LucyError.musicRefused(file)
        }
        if result.errors.contains("-1743") { throw LucyError.musicNotAllowed }
        // Music can report success and still add nothing, so only a real track counts.
        let track = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.status == 0, !track.isEmpty, track != "missing value" else { throw LucyError.musicRefused(file) }
    }
}
