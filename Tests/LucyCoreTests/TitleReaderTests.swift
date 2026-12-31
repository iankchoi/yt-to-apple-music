import Foundation
import Testing
@testable import LucyCore

private func knownArtists(_ text: String) async -> [String] {
    ["SZA", "Juice WRLD", "Clairo", "Lana Del Rey", "Playboi Carti", "BLACKPINK", "Frank Ocean", "India.Arie"]
        .filter { $0.lowercased() == text.lowercased() }
}

@Suite struct TitleReaderTests {
    @Test(arguments: [
        ("SZA - Camp (I Wanna Go) (Unreleased)", "Camp (I Wanna Go)", "SZA", true),
        ("Juice WRLD - Two Of Me (NEW LEAK) - Unreleased", "Two Of Me", "Juice WRLD", true),
        ("Juice WRLD - Timezone (Time Zones) NEW LEAK (Unreleased)", "Timezone (Time Zones)", "Juice WRLD", true),
        ("Clairo - Bags - Recorded At Electric Lady Studios", "Bags (Recorded At Electric Lady Studios)", "Clairo", true),
        ("LET YOU KNOW - SZA (2025 NEW SNOG PREVIEWED ON INSTA)", "LET YOU KNOW", "SZA", true),
        ("Lana Del Rey – All About Ethel (NEW LEAK) (FULL HQ)", "All About Ethel", "Lana Del Rey", true),
        ("Playboi Carti - Jump Out The Coupe (feat. Lil Uzi Vert) ((((UNTAGGED))))", "Jump Out The Coupe (feat. Lil Uzi Vert)", "Playboi Carti", true),
        ("BLACKPINK - “I DON'T UNDERSTAND” LEAKED SONG", "I DON'T UNDERSTAND", "BLACKPINK", true),
        ("frank ocean - american wedding", "american wedding", "Frank Ocean", true),
        ("Unknown Kid - First Song", "First Song", "Unknown Kid", false),
        ("Frank Ocean New Christmas Song (previewed on Instagram)", "Frank Ocean New Christmas Song", "", false),
        // Clutter words can be the real name of a song.
        ("India.Arie - Video", "Video", "India.Arie", true),
        ("Clairo - Bags (Live Audio)", "Bags (Live Audio)", "Clairo", true),
        ("(Unreleased)", "(Unreleased)", "", false),
    ])
    func readsTitle(_ title: String, _ song: String, _ artist: String, _ sure: Bool) async {
        let guess = await TitleReader.read(title, artistNames: knownArtists)
        #expect(guess == TitleGuess(song: song, artist: artist, isSure: sure))
    }
}
