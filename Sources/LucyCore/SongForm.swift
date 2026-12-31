import Foundation
import Observation

/// Everything the window shows and does.
@MainActor @Observable public final class SongForm {
    public enum Phase: Equatable {
        case editing, working(AddStage), added, failed(LucyError)
    }

    public var link = ""
    public var song = ""
    public var artist = ""
    public var album = ""
    public private(set) var cover: Data?
    public private(set) var phase = Phase.editing
    public private(set) var linkProblem: String?
    public private(set) var coverProblem: String?
    public private(set) var needsCheck = false
    public private(set) var isReadingTitle = false
    public private(set) var suggestions: [String] = []
    /// The title couldn't be read because of the connection, so trying the same link again makes sense.
    public private(set) var canReadAgain = false
    public var isFindingCover = false
    public var coverToCrop: CoverImage?

    private let lookup: SongLookup
    private let adder: SongAdding
    private let delay: Duration
    private let fileExists: (URL) -> Bool

    @ObservationIgnored private(set) var linkTask: Task<Void, Never>?
    @ObservationIgnored private(set) var artistTask: Task<Void, Never>?
    @ObservationIgnored private var addTask: Task<Void, Never>?
    /// What Lucy filled in, to tell it apart from what the user typed.
    @ObservationIgnored private var filledSong = ""
    @ObservationIgnored private var filledArtist = ""
    /// Picked from the suggestions, so there's nothing left to suggest.
    @ObservationIgnored private var chosenArtist = ""
    @ObservationIgnored private var currentLink: URL?
    /// A finished file that Music hasn't taken yet, and what it was made from.
    @ObservationIgnored private var waiting: (file: URL, from: Request)?

    private struct Request: Equatable { var link: URL, details: SongDetails, cover: Data }

    public init(lookup: SongLookup, adder: SongAdding, delay: Duration = .milliseconds(250),
                fileExists: @escaping (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) {
        self.lookup = lookup
        self.adder = adder
        self.delay = delay
        self.fileExists = fileExists
    }

    public var coverSearchText: String {
        ([artist, song].map(tidy).filter { !$0.isEmpty } + ["cover art"]).joined(separator: " ")
    }

    // MARK: Link

    public func linkChanged() {
        let new = YouTubeLink.normalize(link)
        if let new, new == currentLink { return }
        linkTask?.cancel()
        linkTask = nil
        currentLink = new
        linkProblem = nil
        canReadAgain = false
        isReadingTitle = new != nil
        // An old failure was about the old link.
        if case .failed = phase { phase = .editing }
        if new != nil, phase == .added {
            phase = .editing
            cover = nil
        }

        guard let new else {
            guard !tidy(link).isEmpty else { return }
            // Wait a moment, so typing a link by hand doesn't show a problem on every key.
            linkTask = Task {
                try? await Task.sleep(for: delay)
                if !Task.isCancelled { linkProblem = LucyError.notYouTube.message }
            }
            return
        }
        linkTask = Task {
            do {
                let title = try await lookup.videoTitle(for: new)
                let guess = await TitleReader.read(title) { [lookup] in await lookup.artistNames(matching: $0) }
                if !Task.isCancelled { fill(guess) }
            } catch {
                if !Task.isCancelled { titleFailed(error) }
            }
            if !Task.isCancelled { isReadingTitle = false }
        }
    }

    private func titleFailed(_ error: Error) {
        linkProblem = (error as? LucyError)?.message
        canReadAgain = error as? LucyError == .offline
        currentLink = nil
        // Names Lucy filled in belong to the link before this one.
        if song == filledSong { song = "" }
        if artist == filledArtist { artist = "" }
        filledSong = ""
        filledArtist = ""
    }

    private func fill(_ guess: TitleGuess) {
        artistTask?.cancel()
        suggestions = []
        if tidy(song).isEmpty || song == filledSong {
            filledSong = guess.song
            song = guess.song
        }
        if tidy(artist).isEmpty || artist == filledArtist {
            filledArtist = guess.artist
            artist = guess.artist
        }
        needsCheck = !guess.isSure || song != guess.song || artist != guess.artist
        if cover == nil { isFindingCover = true }
    }

    // MARK: Names

    public func songChanged() {
        if song != filledSong { needsCheck = false }
    }

    public func artistChanged() {
        guard artist != filledArtist, artist != chosenArtist else { return }
        filledArtist = ""
        chosenArtist = ""
        needsCheck = false
        artistTask?.cancel()
        let text = artist
        artistTask = Task {
            try? await Task.sleep(for: delay)
            if Task.isCancelled { return }
            let names = await lookup.artistNames(matching: text)
            if Task.isCancelled { return }
            suggestions = names == [text] ? [] : Array(names.prefix(5))
        }
    }

    public func chooseArtist(_ name: String) {
        artistTask?.cancel()
        suggestions = []
        needsCheck = false
        filledArtist = ""
        chosenArtist = name
        artist = name
    }

    public func closeSuggestions() {
        artistTask?.cancel()
        suggestions = []
    }

    // MARK: Cover

    public func useCover(_ data: Data) {
        do {
            let image = try CoverImage(data: data)
            coverProblem = nil
            if image.isSquare {
                cover = try image.jpeg(crop: image.centeredSquare)
                isFindingCover = false
            } else {
                coverToCrop = image
            }
        } catch {
            coverDidFail()
        }
    }

    public func finishCrop(_ area: CGRect) {
        guard let image = coverToCrop else { return }
        do { cover = try image.jpeg(crop: area) } catch { coverDidFail() }
        coverToCrop = nil
        isFindingCover = false
    }

    public func cancelCrop() { coverToCrop = nil }

    public func coverDidFail() { coverProblem = LucyError.coverFailed.message }

    // MARK: Adding

    private var request: Request? {
        let details = SongDetails(song: tidy(song), artist: tidy(artist), album: tidy(album))
        guard let link = YouTubeLink.normalize(link), let cover,
              ![details.song, details.artist, details.album].contains("") else { return nil }
        return Request(link: link, details: details, cover: cover)
    }

    public var canAdd: Bool {
        switch phase {
        case .working, .added: false
        // Until the title is read, the names may still belong to the link before this one.
        case .editing, .failed: request != nil && !isReadingTitle
        }
    }

    public func add() async {
        guard canAdd, let request else { return }
        if let file = waiting?.file, !fileExists(file) { waiting = nil }
        closeSuggestions()
        phase = .working(waiting?.from == request ? .addingToMusic : .downloading(0))
        let task = Task { await run(request) }
        addTask = task
        await task.value
    }

    /// Picks up where the last try stopped, unless something was changed since.
    public func tryAgain() async { await add() }

    /// Stops adding and waits until everything has been tidied up.
    public func stop() async {
        addTask?.cancel()
        await addTask?.value
    }

    private func run(_ request: Request) async {
        do {
            if waiting?.from != request {
                waiting = nil
                let file = try await adder.makeFile(link: request.link, details: request.details, cover: request.cover) { stage in
                    Task { @MainActor in self.show(stage) }
                }
                waiting = (file, request)
            }
            guard let file = waiting?.file else { return }
            phase = .working(.addingToMusic)
            try await adder.addToMusic(file)
            waiting = nil
            phase = .added
        } catch is CancellationError {
            phase = .editing
        } catch {
            phase = .failed(error as? LucyError ?? .downloadFailed(error.localizedDescription))
        }
    }

    /// Progress reports can arrive late, so they never move the display back to an earlier step.
    private func show(_ stage: AddStage) {
        switch (phase, stage) {
        case (.working(.downloading), _), (.working(.converting), .converting): phase = .working(stage)
        default: break
        }
    }

    public func addAnother() {
        linkTask?.cancel()
        closeSuggestions()
        link = ""; song = ""; artist = ""; album = ""
        filledSong = ""; filledArtist = ""; chosenArtist = ""
        canReadAgain = false
        currentLink = nil
        cover = nil
        coverToCrop = nil
        linkProblem = nil
        coverProblem = nil
        needsCheck = false
        isReadingTitle = false
        isFindingCover = false
        waiting = nil
        phase = .editing
    }

    private func tidy(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}
