import Foundation
import Testing
@testable import LucyCore

/// Records requests and answers them all the same way.
private final class FakeWeb: @unchecked Sendable {
    var requests: [URLRequest] = []
    let answer: () throws -> (Int, String)
    init(_ answer: @escaping () throws -> (Int, String)) { self.answer = answer }

    var lookup: WebLookup {
        WebLookup { request in
            self.requests.append(request)
            let (status, body) = try self.answer()
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }
    func query(_ name: String) -> String? {
        URLComponents(url: requests[0].url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }
}

@Suite struct LookupsTests {
    let link = URL(string: "https://www.youtube.com/watch?v=CeA92xqw-QI")!

    @Test func getsVideoTitle() async throws {
        let web = FakeWeb { (200, #"{"title":"SZA - Camp"}"#) }
        #expect(try await web.lookup.videoTitle(for: link) == "SZA - Camp")
        #expect(web.requests[0].url!.absoluteString.hasPrefix("https://www.youtube.com/oembed?"))
        #expect(web.query("format") == "json")
        #expect(web.query("url") == link.absoluteString)
    }

    @Test(arguments: [400, 401, 403, 404])
    func missingVideoIsUnavailable(_ status: Int) async {
        let web = FakeWeb { (status, "Not Found") }
        await #expect(throws: LucyError.videoUnavailable) { try await web.lookup.videoTitle(for: link) }
    }

    @Test(arguments: [URLError.Code.notConnectedToInternet, .cannotFindHost, .timedOut, .networkConnectionLost])
    func noConnectionIsOffline(_ code: URLError.Code) async {
        let web = FakeWeb { throw URLError(code) }
        await #expect(throws: LucyError.offline) { try await web.lookup.videoTitle(for: link) }
    }

    @Test func cancelledTitleLookupStaysCancelled() async {
        let web = FakeWeb { throw URLError(.cancelled) }
        await #expect(throws: CancellationError.self) { try await web.lookup.videoTitle(for: link) }
    }

    @Test func getsArtistsWithoutRepeats() async {
        let web = FakeWeb { (200, #"{"results":[{"artistName":"SZA"},{"artistName":"sza"},{"artistName":"SZA & Kendrick"},{}]}"#) }
        #expect(await web.lookup.artistNames(matching: "sz a&b") == ["SZA", "SZA & Kendrick"])
        #expect(web.requests[0].url!.absoluteString.hasPrefix("https://itunes.apple.com/search?"))
        #expect(web.query("term") == "sz a&b")
        #expect(web.query("entity") == "musicArtist")
        #expect(web.query("limit") == "8")
    }

    @Test func artistFailuresAreSilent() async {
        #expect(await FakeWeb { throw URLError(.timedOut) }.lookup.artistNames(matching: "sza") == [])
        #expect(await FakeWeb { (403, #"{"results":[{"artistName":"SZA"}]}"#) }.lookup.artistNames(matching: "sza") == [])
        #expect(await FakeWeb { (200, "<html>") }.lookup.artistNames(matching: "sza") == [])
    }

    @Test func shortTextIsNotSearched() async {
        let web = FakeWeb { (200, #"{"results":[{"artistName":"SZA"}]}"#) }
        #expect(await web.lookup.artistNames(matching: " s ") == [])
        #expect(web.requests.isEmpty)
    }
}
