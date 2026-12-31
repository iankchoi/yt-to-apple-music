import Foundation
import Testing
@testable import LucyCore

@Suite struct YouTubeLinkTests {
    @Test(arguments: [
        "  youtu.be/CeA92xqw-QI?t=30 ",
        "https://www.youtube.com/watch?v=CeA92xqw-QI&list=PL1&index=2",
        "https://www.youtube.com/watch?list=PL1&v=CeA92xqw-QI",
        "https://youtube.com/shorts/CeA92xqw-QI",
        "https://youtube.com/live/CeA92xqw-QI?feature=share",
        "http://m.youtube.com/watch?v=CeA92xqw-QI",
        "music.youtube.com/watch?v=CeA92xqw-QI",
        "HTTPS://WWW.YouTube.com/watch?v=CeA92xqw-QI",
    ])
    func tidiesVideoLinks(_ text: String) {
        #expect(YouTubeLink.normalize(text)?.absoluteString == "https://www.youtube.com/watch?v=CeA92xqw-QI")
    }

    @Test(arguments: [
        "", "hello",
        "https://youtube.com.evil.com/watch?v=CeA92xqw-QI",
        "https://vimeo.com/1",
        "https://www.youtube.com/playlist?list=PL1",
        "https://www.youtube.com/watch?v=short",
        "ftp://youtube.com/watch?v=CeA92xqw-QI",
    ])
    func rejectsEverythingElse(_ text: String) {
        #expect(YouTubeLink.normalize(text) == nil)
    }
}
