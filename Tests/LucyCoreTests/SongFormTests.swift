import Foundation
import Testing
@testable import LucyCore

/// Answers wait here until the test lets them through.
private actor Gate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func open() { isOpen = true; waiting.forEach { $0.resume() }; waiting = [] }
    func pass() async { if !isOpen { await withCheckedContinuation { waiting.append($0) } } }
}

private struct FakeLookup: SongLookup {
    var titles: [String: Result<String, LucyError>] = [:]
    var gates: [String: Gate] = [:]
    var artists = ["SZA", "Clairo"]
    var searched = Box<[String]>([])
    var isOnline = Box(true)

    func videoTitle(for link: URL) async throws -> String {
        let id = String(link.absoluteString.suffix(11))
        await gates[id]?.pass()
        if !isOnline.value { throw LucyError.offline }
        return try titles[id]!.get()
    }
    func artistNames(matching text: String) async -> [String] {
        searched.change { $0.append(text) }
        return artists.filter { $0.lowercased().hasPrefix(text.lowercased()) }
    }
}

private final class FakeAdder: SongAdding, @unchecked Sendable {
    let made = Box<[SongDetails]>([]), sent = Box<[URL]>([])
    let fileErrors = Box<[LucyError]>([]), musicErrors = Box<[LucyError]>([])
    let gate: Gate?
    let neverEnds: Bool
    init(gate: Gate? = nil, neverEnds: Bool = false) { self.gate = gate; self.neverEnds = neverEnds }

    func makeFile(link: URL, details: SongDetails, cover: Data, stage: @escaping @Sendable (AddStage) -> Void) async throws -> URL {
        made.change { $0.append(details) }
        stage(.downloading(0.5))
        await gate?.pass()
        while neverEnds { try await Task.sleep(for: .milliseconds(1)) }
        var error: LucyError?
        fileErrors.change { if !$0.isEmpty { error = $0.removeFirst() } }
        if let error { throw error }
        return URL(filePath: "/music/\(details.song) \(made.value.count).mp3")
    }
    func addToMusic(_ file: URL) async throws {
        sent.change { $0.append(file) }
        var error: LucyError?
        musicErrors.change { if !$0.isEmpty { error = $0.removeFirst() } }
        if let error { throw error }
    }
}

private let linkA = "https://youtu.be/aaaaaaaaaaa", linkB = "https://youtu.be/bbbbbbbbbbb"

@MainActor @Suite(.timeLimit(.minutes(1))) struct SongFormTests {
    private func form(_ lookup: FakeLookup = FakeLookup(), _ adder: FakeAdder = FakeAdder(), fileExists: Bool = true) -> SongForm {
        SongForm(lookup: lookup, adder: adder, delay: .zero, fileExists: { _ in fileExists })
    }
    private func paste(_ link: String, into form: SongForm) async {
        form.link = link
        form.linkChanged()
        await form.linkTask?.value
    }
    private func filled(_ adder: FakeAdder, fileExists: Bool = true) async -> SongForm {
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("SZA - Camp")]), adder, fileExists: fileExists)
        await paste(linkA, into: form)
        form.album = "Unreleased"
        form.useCover(picture(100, 100))
        return form
    }
    private func until(_ condition: () -> Bool) async {
        for _ in 0..<2000 where !condition() { try? await Task.sleep(for: .milliseconds(1)) }
        #expect(condition())
    }

    // MARK: Links

    @Test func goodLinkFillsInTheSong() async {
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("SZA - Camp (Unreleased)")]))
        await paste(linkA, into: form)
        #expect(form.song == "Camp")
        #expect(form.artist == "SZA")
        #expect(form.isFindingCover)
        #expect(!form.needsCheck)
        #expect(!form.isReadingTitle)
        #expect(form.linkProblem == nil)
        #expect(form.coverSearchText == "SZA Camp cover art")
    }

    @Test func unsureGuessAsksForACheckUntilEdited() async {
        for edit in [{ (f: SongForm) in f.song = "Song"; f.songChanged() }, { f in f.artist = "Kid"; f.artistChanged() }] {
            let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("Unknown - First")]))
            await paste(linkA, into: form)
            #expect(form.needsCheck)
            // The window reports Lucy's own changes too. Those don't count as a check.
            form.songChanged(); form.artistChanged()
            #expect(form.needsCheck)
            edit(form)
            #expect(!form.needsCheck)
        }
    }

    @Test func badLinkSaysSoUntilCleared() async {
        let form = form()
        await paste("hello", into: form)
        #expect(form.linkProblem == LucyError.notYouTube.message)
        await paste("", into: form)
        #expect(form.linkProblem == nil)
    }

    @Test func slowOldLinkCantOverwriteANewerOne() async {
        let slow = Gate()
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("SZA - Old"), "bbbbbbbbbbb": .success("Clairo - New")], gates: ["aaaaaaaaaaa": slow]))
        form.link = linkA; form.linkChanged()
        let old = form.linkTask
        await paste(linkB, into: form)
        await slow.open()
        await old?.value
        #expect(form.song == "New")
        #expect(form.artist == "Clairo")
        #expect(!form.isReadingTitle)
    }

    @Test func clearingTheLinkStopsReading() async {
        let slow = Gate()
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("SZA - Old")], gates: ["aaaaaaaaaaa": slow]))
        form.link = linkA; form.linkChanged()
        #expect(form.isReadingTitle)
        let old = form.linkTask
        await paste("", into: form)
        #expect(!form.isReadingTitle)
        await slow.open()
        await old?.value
        #expect(form.song == "")
        #expect(!form.isFindingCover)
    }

    @Test func typingWhileTheTitleLoadsWins() async {
        let slow = Gate()
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("SZA - Camp")], gates: ["aaaaaaaaaaa": slow]))
        form.link = linkA; form.linkChanged()
        form.song = "My Name"; form.songChanged()
        await slow.open()
        await form.linkTask?.value
        #expect(form.song == "My Name")
        #expect(form.artist == "SZA")
    }

    @Test func nextLinkReplacesFilledNamesButKeepsTypedOnes() async {
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("SZA - Old"), "bbbbbbbbbbb": .success("Clairo - New")]))
        await paste(linkA, into: form)
        form.song = "Typed"; form.songChanged()
        await paste(linkB, into: form)
        #expect(form.song == "Typed")
        #expect(form.artist == "Clairo")
        #expect(form.needsCheck)
    }

    @Test func failedTitleLeavesFieldsAloneAndDoesntBlockAdding() async {
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .failure(.videoUnavailable)]))
        form.song = "Camp"; form.artist = "SZA"; form.album = "X"; form.useCover(picture(100, 100))
        await paste(linkA, into: form)
        #expect(form.linkProblem == LucyError.videoUnavailable.message)
        #expect(form.song == "Camp")
        #expect(form.canAdd)
    }

    // MARK: Artists

    @Test func suggestsAtMostFiveArtists() async {
        let form = form(FakeLookup(artists: (1...8).map { "Artist \($0)" }))
        form.artist = "art"; form.artistChanged()
        await form.artistTask?.value
        #expect(form.suggestions == (1...5).map { "Artist \($0)" })
    }

    @Test func choosingAnArtistClosesSuggestions() async {
        let lookup = FakeLookup()
        let form = form(lookup)
        form.artist = "sz"; form.artistChanged()
        await form.artistTask?.value
        #expect(form.suggestions == ["SZA"])
        form.chooseArtist("SZA")
        form.artistChanged()
        await form.artistTask?.value
        #expect(form.artist == "SZA")
        #expect(form.suggestions == [])
        #expect(lookup.searched.value == ["sz"])
    }

    @Test func exactArtistNeedsNoSuggestion() async {
        let form = form()
        form.artist = "SZA"; form.artistChanged()
        await form.artistTask?.value
        #expect(form.suggestions == [])
    }

    // MARK: Covers

    @Test func squareCoverIsUsedStraightAway() {
        let form = form()
        form.isFindingCover = true
        form.useCover(picture(120, 120))
        #expect(form.cover != nil)
        #expect(!form.isFindingCover)
        #expect(form.coverToCrop == nil)
    }

    @Test func otherShapesAreCroppedFirst() throws {
        let form = form()
        form.isFindingCover = true
        form.useCover(picture(400, 200))
        #expect(form.cover == nil)
        #expect(form.coverToCrop?.pixelSize.width == 400)
        form.cancelCrop()
        #expect(form.coverToCrop == nil)
        #expect(form.isFindingCover)
        form.useCover(picture(400, 200))
        form.finishCrop(CGRect(x: 0, y: 0, width: 150, height: 150))
        #expect(try CoverImage(data: #require(form.cover)).pixelSize.width == 150)
        #expect(form.coverToCrop == nil)
        #expect(!form.isFindingCover)
    }

    @Test func badCoverKeepsTheOldOne() {
        let form = form()
        form.useCover(picture(100, 100))
        let old = form.cover
        form.useCover(Data("no".utf8))
        #expect(form.cover == old)
        #expect(form.coverProblem == LucyError.coverFailed.message)
        form.useCover(picture(90, 90))
        #expect(form.coverProblem == nil)
    }

    // MARK: Adding

    @Test func everythingIsNeededBeforeAdding() async {
        let form = await filled(FakeAdder())
        #expect(form.canAdd)
        for field in [\SongForm.link, \.song, \.artist, \.album] {
            let old = form[keyPath: field]
            form[keyPath: field] = "  "
            #expect(!form.canAdd)
            form[keyPath: field] = old
        }
        let bare = self.form()
        bare.link = linkA; bare.song = "a"; bare.artist = "b"; bare.album = "c"
        #expect(!bare.canAdd)
    }

    @Test func addsWithTidiedDetails() async {
        let adder = FakeAdder()
        let form = await filled(adder)
        form.album = "  Unreleased "
        await form.add()
        #expect(form.phase == .added)
        #expect(adder.made.value == [SongDetails(song: "Camp", artist: "SZA", album: "Unreleased")])
        #expect(adder.sent.value.count == 1)
        #expect(!form.canAdd)
    }

    @Test func addingTwiceAtOnceMakesOneFile() async {
        let gate = Gate(), adder = FakeAdder(gate: gate)
        let form = await filled(adder)
        async let first: Void = form.add()
        await until { form.phase == .working(.downloading(0.5)) }
        #expect(!form.canAdd)
        await form.add()
        await gate.open()
        await first
        #expect(adder.made.value.count == 1)
        #expect(form.phase == .added)
    }

    @Test func failedDownloadKeepsEverythingAndStartsAgain() async {
        let adder = FakeAdder()
        adder.fileErrors.change { $0 = [.downloadFailed("x")] }
        let form = await filled(adder)
        let cover = form.cover
        await form.add()
        #expect(form.phase == .failed(.downloadFailed("x")))
        #expect([form.link, form.song, form.artist, form.album] == [linkA, "Camp", "SZA", "Unreleased"])
        #expect(form.cover == cover)
        await form.tryAgain()
        #expect(form.phase == .added)
        #expect(adder.made.value.count == 2)
    }

    @Test(arguments: [LucyError.musicNotAllowed, .musicRefused(URL(filePath: "/x"))])
    func musicProblemOnlyRepeatsTheMusicStep(_ error: LucyError) async {
        let adder = FakeAdder()
        adder.musicErrors.change { $0 = [error] }
        let form = await filled(adder)
        await form.add()
        #expect(form.phase == .failed(error))
        await form.tryAgain()
        #expect(form.phase == .added)
        #expect(adder.made.value.count == 1)
        #expect(adder.sent.value.count == 2)
        #expect(Set(adder.sent.value).count == 1)
    }

    @Test func changesAfterAMusicProblemStartOver() async {
        for change in [{ (f: SongForm) in f.album = "Other" }, { f in f.useCover(picture(80, 80)) }] {
            let adder = FakeAdder()
            adder.musicErrors.change { $0 = [.musicNotAllowed] }
            let form = await filled(adder)
            await form.add()
            change(form)
            await form.tryAgain()
            #expect(adder.made.value.count == 2)
            #expect(adder.sent.value.last?.lastPathComponent == "Camp 2.mp3")
        }
    }

    @Test func stoppingGoesBackToEditing() async {
        let adder = FakeAdder(neverEnds: true)
        let form = await filled(adder)
        async let adding: Void = form.add()
        await until { form.phase == .working(.downloading(0.5)) }
        await form.stop()
        #expect(form.phase == .editing)
        #expect(form.song == "Camp")
        await adding
        #expect(adder.sent.value.isEmpty)
    }

    @Test func addAnotherClearsEverything() async {
        let form = await filled(FakeAdder())
        await form.add()
        form.addAnother()
        #expect([form.link, form.song, form.artist, form.album] == ["", "", "", ""])
        #expect(form.cover == nil)
        #expect(form.phase == .editing)
        #expect(!form.needsCheck && !form.isFindingCover && form.suggestions.isEmpty)
        await paste(linkA, into: form)
        #expect(form.song == "Camp")
    }

    @Test func pastingANewLinkAfterAddingStartsANewSong() async {
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("SZA - Old"), "bbbbbbbbbbb": .success("Clairo - New")]))
        await paste(linkA, into: form)
        form.album = "X"; form.useCover(picture(100, 100))
        await form.add()
        await paste(linkB, into: form)
        #expect(form.phase == .editing)
        #expect(form.song == "New")
        #expect(form.isFindingCover)
        #expect(form.cover == nil)
    }

    // MARK: Found in review

    @Test func cantAddWhileTheTitleIsStillLoading() async {
        let slow = Gate(), adder = FakeAdder()
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("SZA - Old"), "bbbbbbbbbbb": .success("Clairo - New")], gates: ["bbbbbbbbbbb": slow]), adder)
        await paste(linkA, into: form)
        form.album = "X"; form.useCover(picture(100, 100))
        #expect(form.canAdd)
        form.link = linkB; form.linkChanged()
        #expect(!form.canAdd)
        await form.add()
        await slow.open()
        await form.linkTask?.value
        #expect(adder.made.value.isEmpty)
        #expect(form.canAdd)
    }

    @Test func chosenArtistSurvivesALateTitle() async {
        let slow = Gate()
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("No dash here"), "bbbbbbbbbbb": .success("SZA - Next")], gates: ["aaaaaaaaaaa": slow]))
        form.link = linkA; form.linkChanged()
        form.artist = "cla"; form.artistChanged()
        form.chooseArtist("Clairo"); form.artistChanged()
        await slow.open()
        await form.linkTask?.value
        #expect(form.artist == "Clairo")
        await paste(linkB, into: form)
        #expect(form.artist == "Clairo")
        #expect(form.needsCheck)
    }

    @Test func unreadableSecondLinkDoesntKeepTheFirstSongsNames() async {
        let form = form(FakeLookup(titles: ["aaaaaaaaaaa": .success("SZA - Old"), "bbbbbbbbbbb": .failure(.offline)]))
        await paste(linkA, into: form)
        form.artist = "Typed"; form.artistChanged()
        await paste(linkB, into: form)
        #expect(form.song == "")
        #expect(form.artist == "Typed")
    }

    @Test func newLinkClearsAnOldFailure() async {
        let adder = FakeAdder()
        adder.fileErrors.change { $0 = [.videoUnavailable] }
        let form = await filled(adder)
        await form.add()
        #expect(form.phase == .failed(.videoUnavailable))
        await paste("", into: form)
        #expect(form.phase == .editing)
    }

    @Test func titleCanBeReadAgainAfterBeingOffline() async {
        var lookup = FakeLookup(titles: ["aaaaaaaaaaa": .failure(.offline)])
        let online = Box(false)
        lookup.isOnline = online
        lookup.titles["aaaaaaaaaaa"] = .success("SZA - Camp")
        let form = form(lookup)
        await paste(linkA, into: form)
        #expect(form.canReadAgain)
        online.change { $0 = true }
        form.linkChanged()
        #expect(!form.canReadAgain)
        await form.linkTask?.value
        #expect(form.song == "Camp")
        #expect(form.linkProblem == nil)
    }

    @Test func missingSavedFileIsMadeAgain() async {
        let adder = FakeAdder()
        adder.musicErrors.change { $0 = [.musicNotAllowed] }
        let form = await filled(adder, fileExists: false)
        await form.add()
        await form.tryAgain()
        #expect(form.phase == .added)
        #expect(adder.made.value.count == 2)
    }
}
