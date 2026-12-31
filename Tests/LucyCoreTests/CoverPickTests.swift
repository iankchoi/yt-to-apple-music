import Foundation
import Testing
@testable import LucyCore

@Suite struct CoverPickTests {
    private func web(_ answers: [String: Data], asked: Box<[URLRequest]> = Box([])) -> Fetch {
        { request in
            asked.change { $0.append(request) }
            guard let data = answers[request.url!.absoluteString] else { throw URLError(.badServerResponse) }
            return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }
    private func urls(_ texts: String...) -> [URL] { texts.map { URL(string: $0)! } }

    @Test(arguments: ImageSearch.allCases)
    func searchTextIsEscaped(_ engine: ImageSearch) {
        let text = "A & B \"C\" + é"
        let url = engine.url(for: text)
        let hosts: [ImageSearch: String] = [.google: "www.google.com", .bing: "www.bing.com", .duckDuckGo: "duckduckgo.com"]
        #expect(url.host() == hosts[engine])
        #expect(url.query(percentEncoded: true)!.contains("q=A%20%26%20B%20%22C%22%20%2B%20%C3%A9"))
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.contains { $0.name == "q" && $0.value == text })
    }

    @Test func firstPictureThatWorksWins() async throws {
        let asked = Box<[URLRequest]>([])
        let good = picture(100, 100), other = picture(50, 50)
        let fetch = web(["https://a.com/1": Data("<html>blocked".utf8), "https://a.com/2": good, "https://a.com/3": other], asked: asked)
        let pick = CoverPick(candidates: urls("https://a.com/0", "https://a.com/1", "https://a.com/2", "https://a.com/3"), page: URL(string: "https://www.google.com/search?q=x"))
        #expect(try await pick.load(fetch: fetch) == good)
        #expect(asked.value.count == 3)
    }

    @Test func inlinePicturesWork() async throws {
        let small = picture(90, 90)
        let pick = CoverPick(candidates: urls("data:image/png;base64,\(small.base64EncodedString())"), page: nil)
        #expect(try await pick.load(fetch: web([:])) == small)
    }

    @Test func filesOnTheMacAreNeverRead() async throws {
        let temp = TempFolder(), file = temp.url.appending(path: "private.png")
        try picture(90, 90).write(to: file)
        let asked = Box<[URLRequest]>([])
        await #expect(throws: LucyError.coverFailed) {
            try await CoverPick(candidates: [file, URL(string: "ftp://a.com/1")!], page: nil).load(fetch: web([:], asked: asked))
        }
        #expect(asked.value.isEmpty)
    }

    @Test func hugeDownloadsAreRefused() async {
        let huge = picture(90, 90) + Data(count: 30_000_001)
        await #expect(throws: LucyError.coverFailed) {
            try await CoverPick(candidates: urls("https://a.com/1"), page: nil).load(fetch: web(["https://a.com/1": huge]))
        }
    }

    @Test func nothingUsableIsAFailure() async {
        await #expect(throws: LucyError.coverFailed) { try await CoverPick(candidates: [], page: nil).load(fetch: web([:])) }
        await #expect(throws: LucyError.coverFailed) {
            try await CoverPick(candidates: urls("https://a.com/1"), page: nil).load(fetch: web([:]))
        }
    }
}
