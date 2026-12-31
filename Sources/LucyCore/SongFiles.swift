import Foundation

/// Names finished songs and keeps them in one folder.
public struct SongFiles: Sendable {
    private let folder: URL

    public init(folder: URL) { self.folder = folder }

    public static var standard: SongFiles {
        SongFiles(folder: URL.musicDirectory.appending(path: "Lucy"))
    }

    public static func baseName(artist: String, song: String) -> String {
        let artist = String(tidy(artist).drop { $0 == "." || $0 == " " })
        let song = tidy(song)
        var name = song.isEmpty ? "Untitled" : song
        if !artist.isEmpty { name = "\(artist) - \(name)" }
        name = String(name.drop { $0 == "." || $0 == " " })
        while name.utf8.count > 200 { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Untitled" : name
    }

    /// Moves a finished song into the folder without ever replacing another one.
    public func save(_ finished: URL, artist: String, song: String) throws -> URL {
        let manager = FileManager.default
        // Copy in under a hidden name first, so a half-copied song is never visible.
        let waiting = folder.appending(path: ".\(UUID().uuidString).mp3")
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try manager.moveItem(at: finished, to: waiting)
            let base = Self.baseName(artist: artist, song: song)
            var number = 1
            while true {
                let name = number == 1 ? "\(base).mp3" : "\(base) \(number).mp3"
                let place = folder.appending(path: name)
                do {
                    try manager.moveItem(at: waiting, to: place)
                    return place
                } catch let error as CocoaError where error.code == .fileWriteFileExists {
                    number += 1
                }
            }
        } catch {
            try? manager.removeItem(at: waiting)
            throw LucyError.cantSave(error.localizedDescription)
        }
    }

    private static func tidy(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.compactMap { scalar in
            if scalar == "/" || scalar == ":" { return "-" }
            return scalar.properties.generalCategory == .control ? nil : scalar
        })).trimmingCharacters(in: .whitespaces)
    }
}
