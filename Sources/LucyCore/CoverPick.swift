import Foundation

public enum ImageSearch: String, CaseIterable, Sendable {
    case google = "Google", bing = "Bing", duckDuckGo = "DuckDuckGo"

    public func url(for text: String) -> URL {
        let start = switch self {
        case .google: "https://www.google.com/search?udm=2"
        case .bing: "https://www.bing.com/images/search?form=HDRSC2"
        case .duckDuckGo: "https://duckduckgo.com/?iax=images&ia=images"
        }
        var allowed = CharacterSet.alphanumerics
        allowed.formIntersection(CharacterSet(charactersIn: Unicode.Scalar(0)...Unicode.Scalar(127)))
        allowed.insert(charactersIn: "-._~")
        return URL(string: "\(start)&q=\(text.addingPercentEncoding(withAllowedCharacters: allowed)!)")!
    }
}

/// A picture chosen on a web page, as a list of addresses to try, best first.
public struct CoverPick: Sendable {
    public var candidates: [URL]
    public var page: URL?

    public init(candidates: [URL], page: URL?) {
        self.candidates = candidates
        self.page = page
    }

    public func load(fetch: Fetch = WebLookup.overTheWeb) async throws -> Data {
        for address in candidates {
            try Task.checkCancellation()
            guard let data = await data(from: address, fetch), data.count <= 30_000_000,
                  (try? CoverImage(data: data)) != nil else { continue }
            return data
        }
        try Task.checkCancellation()
        throw LucyError.coverFailed
    }

    /// Only the web and pictures inside the page itself. A page must not be able to name a file on this Mac.
    private func data(from address: URL, _ fetch: Fetch) async -> Data? {
        switch address.scheme?.lowercased() {
        case "data":
            return try? Data(contentsOf: address)
        case "https", "http":
            var request = URLRequest(url: address)
            // Some sites only send pictures to visitors who came from a page.
            if let page { request.setValue(page.absoluteString, forHTTPHeaderField: "Referer") }
            guard let (data, response) = try? await fetch(request), response.statusCode == 200 else { return nil }
            return data
        default:
            return nil
        }
    }
}
