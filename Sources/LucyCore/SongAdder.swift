import Foundation

public enum AddStage: Equatable, Sendable {
    case downloading(Double), converting, addingToMusic
}

public protocol SongAdding: Sendable {
    /// Downloads, converts and saves the song. Adding it to Music is separate, so it can be tried again on its own.
    func makeFile(link: URL, details: SongDetails, cover: Data, stage: @escaping @Sendable (AddStage) -> Void) async throws -> URL
    func addToMusic(_ file: URL) async throws
}

public struct SongAdder: SongAdding {
    private let downloader: Downloader
    private let converter: Converter
    private let files: SongFiles
    private let music: MusicAdding
    private let workFolder: URL

    public init(downloader: Downloader, converter: Converter, files: SongFiles, music: MusicAdding,
                workFolder: URL = FileManager.default.temporaryDirectory) {
        self.downloader = downloader
        self.converter = converter
        self.files = files
        self.music = music
        self.workFolder = workFolder
    }

    public func makeFile(link: URL, details: SongDetails, cover: Data, stage: @escaping @Sendable (AddStage) -> Void) async throws -> URL {
        let folder = workFolder.appending(path: "Lucy-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw LucyError.cantSave(error.localizedDescription)
        }
        defer { try? FileManager.default.removeItem(at: folder) }

        stage(.downloading(0))
        let audio = try await downloader.download(link, into: folder) { stage(.downloading($0)) }
        stage(.converting)
        let song = try await converter.makeMP3(from: audio, cover: cover, details: details, in: folder)
        try Task.checkCancellation()
        return try files.save(song, artist: details.artist, song: details.song)
    }

    public func addToMusic(_ file: URL) async throws { try await music.add(file) }
}
