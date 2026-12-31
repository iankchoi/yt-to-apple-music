import Foundation

/// Gets a video's audio with yt-dlp.
public struct Downloader: @unchecked Sendable {
    private static let lastUpdateKey = "lastDownloaderUpdate"
    private let tools: Tools
    private let runner: ToolRunning
    private let defaults: UserDefaults

    public init(tools: Tools, runner: ToolRunning, defaults: UserDefaults) {
        self.tools = tools
        self.runner = runner
        self.defaults = defaults
    }

    public func download(_ link: URL, into folder: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        do {
            return try await attempt(link, folder, progress)
        } catch LucyError.downloadFailed {
            // YouTube changes often, and a newer yt-dlp usually fixes it.
            await update(now: Date())
            try Task.checkCancellation()
            try await repairIfBroken()
            return try await attempt(link, folder, progress)
        }
    }

    public func updateIfDue(now: Date) async {
        if let last = defaults.object(forKey: Self.lastUpdateKey) as? Date, now.timeIntervalSince(last) < 24 * 3600 { return }
        await update(now: now)
    }

    private func update(now: Date) async {
        defaults.set(now, forKey: Self.lastUpdateKey)
        _ = try? await runner.run(tools.ytDlp, ["--ignore-config", "-U"], onLine: nil)
    }

    /// The copy that updates itself could be damaged, or too new for this Mac. The included one always works.
    private func repairIfBroken() async throws {
        guard let included = tools.includedYtDlp else { return }
        do {
            if try await runner.run(tools.ytDlp, ["--version"], onLine: nil).status == 0 { return }
        } catch is CancellationError {
            throw CancellationError()
        } catch {}
        try? Tools.install(included, as: tools.ytDlp)
    }

    private func attempt(_ link: URL, _ folder: URL, _ progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let result: ToolResult
        do {
            result = try await runner.run(tools.ytDlp, [
                "--ignore-config", "--no-playlist", "--fixup", "never", "--newline", "-f", "bestaudio/best",
                "--js-runtimes", "deno:\(tools.deno.path)", "-o", "\(folder.path)/audio.%(ext)s",
                "--no-simulate", "--print", "after_move:filepath", "--progress", "--", link.absoluteString,
            ]) { line in
                if let part = line.wholeMatch(of: #/\[download\]\s+([\d.]+)% of.*/#), let percent = Double(part.1) {
                    progress(percent / 100)
                }
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LucyError.downloadFailed(error.localizedDescription)
        }

        guard result.status == 0 else { throw Self.reason(result.errors) }
        guard let path = result.output.split(separator: "\n").last.map(String.init),
              FileManager.default.fileExists(atPath: path) else {
            throw LucyError.downloadFailed("No file was downloaded. \(result.errors)")
        }
        return URL(filePath: path)
    }

    private static func reason(_ errors: String) -> LucyError {
        func mentions(_ phrases: [String]) -> Bool { phrases.contains { errors.localizedCaseInsensitiveContains($0) } }
        // YouTube words its temporary limits like a missing video.
        if mentions(["rate-limited", "try again later"]) { return .downloadFailed(errors) }
        if mentions(["Private video", "Video unavailable", "video is unavailable", "confirm your age", "removed",
                     "available in your country", "members-only"]) { return .videoUnavailable }
        if mentions(["Failed to resolve", "Unable to connect", "Network is unreachable"]) { return .offline }
        return .downloadFailed(errors)
    }
}
