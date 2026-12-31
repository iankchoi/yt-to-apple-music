import Foundation

public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

public protocol SongLookup: Sendable {
    func videoTitle(for link: URL) async throws -> String
    func artistNames(matching text: String) async -> [String]
}

public struct WebLookup: SongLookup {
    private let fetch: Fetch

    public init(fetch: @escaping Fetch = WebLookup.overTheWeb) { self.fetch = fetch }

    public static let overTheWeb: Fetch = { request in
        var request = request
        request.timeoutInterval = 10
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, response)
    }

    public func videoTitle(for link: URL) async throws -> String {
        struct Video: Decodable { var title: String }
        let request = Self.request("https://www.youtube.com/oembed", ["format": "json", "url": link.absoluteString])
        do {
            let (data, response) = try await fetch(request)
            if [400, 401, 403, 404].contains(response.statusCode) { throw LucyError.videoUnavailable }
            return try JSONDecoder().decode(Video.self, from: data).title
        } catch let error as LucyError {
            throw error
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LucyError.offline
        }
    }

    public func artistNames(matching text: String) async -> [String] {
        struct Results: Decodable {
            struct Artist: Decodable { var artistName: String? }
            var results: [Artist]
        }
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { return [] }
        let request = Self.request("https://itunes.apple.com/search", ["term": text, "entity": "musicArtist", "limit": "8"])
        guard let (data, response) = try? await fetch(request), response.statusCode == 200,
              let found = try? JSONDecoder().decode(Results.self, from: data) else { return [] }
        var seen = Set<String>()
        return found.results.compactMap(\.artistName).filter { seen.insert($0.lowercased()).inserted }
    }

    private static func request(_ address: String, _ query: [String: String]) -> URLRequest {
        var parts = URLComponents(string: address)!
        parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves "+" alone, and servers read it as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return URLRequest(url: parts.url!)
    }
}
