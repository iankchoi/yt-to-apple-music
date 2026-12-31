import Foundation
import Testing
@testable import LucyCore

@Suite struct ToolRunnerTests {
    let runner = ToolRunner()

    @Test func argumentsArriveUnchanged() async throws {
        let result = try await runner.run(URL(filePath: "/bin/echo"), ["a b", "\"q\" 'q'", "$HOME;ls"], onLine: nil)
        #expect(result.output == "a b \"q\" 'q' $HOME;ls\n")
    }
    @Test func returnsStatusAndBothOutputs() async throws {
        let result = try await runner.run(URL(filePath: "/bin/sh"), ["-c", "echo out; echo err >&2; exit 3"], onLine: nil)
        #expect(result.status == 3)
        #expect(result.output == "out\n")
        #expect(result.errors == "err\n")
    }
    @Test func reportsWholeLines() async throws {
        let lines = Box<[String]>([])
        _ = try await runner.run(URL(filePath: "/bin/sh"), ["-c", "printf 'on'; sleep 0.1; printf 'e\\ntwo é\\nlast'"]) { line in
            lines.change { $0.append(line) }
        }
        #expect(lines.value == ["one", "two é", "last"])
    }
    @Test(.timeLimit(.minutes(1))) func lotsOfOutputDoesntHang() async throws {
        let result = try await runner.run(URL(filePath: "/bin/sh"), ["-c", "yes | head -c 1000000; yes | head -c 1000000 >&2"], onLine: nil)
        #expect(result.output.utf8.count == 1_000_000)
        #expect(result.errors.utf8.count == 1_000_000)
    }
    @Test(.timeLimit(.minutes(1))) func cancellingStopsTheProgram() async throws {
        let started = Date()
        let pid = Box("")
        let task = Task {
            try await runner.run(URL(filePath: "/bin/sh"), ["-c", "echo $$; sleep 30; echo done"]) { line in pid.change { $0 = line } }
        }
        while pid.value.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(Date().timeIntervalSince(started) < 10)
        #expect(kill(Int32(pid.value)!, 0) == -1)
    }
    @Test func endlessOutputCanBeCancelled() async throws {
        let task = Task { try await runner.run(URL(filePath: "/usr/bin/yes"), [], onLine: nil) }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
    @Test func missingProgramThrows() async {
        await #expect(throws: (any Error).self) { try await runner.run(URL(filePath: "/no/such/tool"), [], onLine: nil) }
    }
}

@Suite struct ToolsTests {
    private func included(_ temp: TempFolder, version: String) throws -> URL {
        let folder = temp.url.appending(path: "included")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["yt-dlp", "deno", "ffmpeg"] { try program(version, at: folder.appending(path: name)) }
        try Data(version.utf8).write(to: folder.appending(path: "yt-dlp.version"))
        return folder
    }
    private func program(_ version: String, at place: URL) throws {
        try Data("#!/bin/sh\necho \(version)\n".utf8).write(to: place)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: place.path)
    }
    private func text(_ file: URL) throws -> String { try String(contentsOf: file, encoding: .utf8) }

    @Test func copiesTheDownloaderSoItCanUpdate() throws {
        let temp = TempFolder(), support = temp.url.appending(path: "support/Lucy")
        let source = try included(temp, version: "2026.12.12")
        let mark = Array("0081;0;Safari;".utf8)
        #expect(setxattr(source.appending(path: "yt-dlp").path, "com.apple.quarantine", mark, mark.count, 0, 0) == 0)

        let tools = try Tools.prepare(included: source, support: support)
        #expect(tools.ytDlp == support.appending(path: "yt-dlp"))
        #expect(tools.deno == source.appending(path: "deno"))
        #expect(FileManager.default.isExecutableFile(atPath: tools.ytDlp.path))
        #expect(getxattr(tools.ytDlp.path, "com.apple.quarantine", nil, 0, 0, 0) == -1)
        #expect(getxattr(source.appending(path: "yt-dlp").path, "com.apple.quarantine", nil, 0, 0, 0) > 0)
    }
    @Test func newerIncludedDownloaderReplacesAnOlderCopy() throws {
        let temp = TempFolder(), support = temp.url.appending(path: "support")
        _ = try Tools.prepare(included: included(temp, version: "2026.12.12"), support: support)
        let tools = try Tools.prepare(included: included(temp, version: "2027.02.01"), support: support)
        #expect(try text(tools.ytDlp).contains("2027.02.01"))
    }
    @Test func selfUpdatedCopyIsKept() throws {
        let temp = TempFolder(), support = temp.url.appending(path: "support")
        let tools = try Tools.prepare(included: included(temp, version: "2026.12.12"), support: support)
        try program("2027.05.01", at: tools.ytDlp)
        _ = try Tools.prepare(included: included(temp, version: "2027.02.01"), support: support)
        #expect(try text(tools.ytDlp).contains("2027.05.01"))
    }
}
