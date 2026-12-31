import Foundation
import Testing
@testable import LucyCore

@Suite struct SongFilesTests {
    let temp = FileManager.default.temporaryDirectory.appending(path: "lucy-test-\(UUID().uuidString)")

    private func finished(_ text: String) throws -> URL {
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let file = temp.appending(path: "work-\(UUID().uuidString).mp3")
        try Data(text.utf8).write(to: file)
        return file
    }
    private func names(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    @Test func namesAreArtistThenSong() {
        #expect(SongFiles.baseName(artist: "SZA", song: "Camp") == "SZA - Camp")
    }
    @Test func unsafeCharactersAreReplaced() {
        let name = SongFiles.baseName(artist: "AC/DC", song: "Can't: \"Stop\"\n")
        #expect(name == "AC-DC - Can't- \"Stop\"")
    }
    @Test func leadingDotIsRemoved() {
        #expect(SongFiles.baseName(artist: ".38 Special", song: "Hold On") == "38 Special - Hold On")
    }
    @Test func emojiAndAccentsStay() {
        #expect(SongFiles.baseName(artist: "Beyoncé", song: "Halo 🎧") == "Beyoncé - Halo 🎧")
    }
    @Test func emptyNamesBecomeUntitled() {
        #expect(SongFiles.baseName(artist: "..", song: "\u{0}") == "Untitled")
    }
    @Test func longNamesAreCutOnAWholeCharacter() {
        let name = SongFiles.baseName(artist: "A", song: String(repeating: "👩‍🎤", count: 300))
        #expect(name.utf8.count <= 200)
        #expect(name.utf8.count > 180)
        #expect(name.dropFirst(4).allSatisfy { $0 == "👩‍🎤" })
    }

    @Test func repeatedNamesGetANumber() throws {
        defer { try? FileManager.default.removeItem(at: temp) }
        let files = SongFiles(folder: temp.appending(path: "Music/Lucy"))
        let first = try files.save(finished("one"), artist: "A", song: "Intro")
        let second = try files.save(finished("two"), artist: "a", song: "INTRO")
        let third = try files.save(finished("three"), artist: "A", song: "Intro")
        #expect(first.lastPathComponent == "A - Intro.mp3")
        #expect(second.lastPathComponent == "a - INTRO 2.mp3")
        #expect(third.lastPathComponent == "A - Intro 3.mp3")
        #expect(try String(contentsOf: first, encoding: .utf8) == "one")
        #expect(try names(in: temp.appending(path: "Music/Lucy")).count == 3)
    }

    @Test func failedSaveSaysSo() throws {
        defer { try? FileManager.default.removeItem(at: temp) }
        let blocker = try finished("a file where the folder should be")
        let song = try finished("song")
        #expect { try SongFiles(folder: blocker).save(song, artist: "A", song: "B") } throws: {
            if case LucyError.cantSave = $0 { true } else { false }
        }
    }
}
