import Foundation

public enum YouTubeLink {
    private static let hosts: Set = ["youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com"]

    /// Turns any pasted YouTube video address into a plain link to that one video.
    public static func normalize(_ text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "https://" + text }
        guard let parts = URLComponents(string: text),
              ["http", "https"].contains(parts.scheme?.lowercased()),
              let host = parts.host?.lowercased() else { return nil }

        let path = parts.path.split(separator: "/").map(String.init)
        var id: String?
        if host == "youtu.be" {
            id = path.first
        } else if hosts.contains(host) {
            if path == ["watch"] {
                id = parts.queryItems?.first { $0.name == "v" }?.value
            } else if path.count >= 2, ["shorts", "live", "embed", "v"].contains(path[0]) {
                id = path[1]
            }
        }
        guard let id, id.wholeMatch(of: #/[A-Za-z0-9_-]{11}/#) != nil else { return nil }
        return URL(string: "https://www.youtube.com/watch?v=\(id)")
    }
}
