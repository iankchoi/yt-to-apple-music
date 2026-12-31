import Foundation

public struct TitleGuess: Equatable, Sendable {
    public var song: String
    public var artist: String
    public var isSure: Bool
}

/// Reads "Artist - Song (Unreleased) (HQ)" the way a person would.
public enum TitleReader {
    /// Words people add to video titles that aren't part of the song's name.
    private static let clutter = #"\b(unreleased|leak(ed)?|snippet|lyrics?|visuali[sz]er|official|audio|video|hq|lq|hd|4k|untagged|restored|previewed|new song|full song)\b"#
    /// Words that describe the recording, so they are worth keeping.
    private static let keep = #"\b(live|cover(ed)?|remix(ed)?|acoustic|demo|version|verse|feat|ft|session|recorded|prod)\b"#
    private static let onlyClutter = #"^[(\[]*((new|full|music|song|unreleased|leak(ed)?|snippet|lyrics?|visuali[sz]er|official|audio|video|hq|lq|hd|4k|untagged|restored)\s*)+[)\]]*$"#
    private static let trailingClutter = #"\s+(new leak|leaked song|unreleased( song)?|official (music )?(video|audio)|lyrics)\s*$"#

    public static func clean(_ text: String) -> String {
        var result = text
        let brackets = try! NSRegularExpression(pattern: #"[(\[]+[^()\[\]]*[)\]]+"#)
        for match in brackets.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            let group = String(result[range])
            if has(clutter, group), !has(keep, group) { result.removeSubrange(range) }
        }
        result = replace(trailingClutter, in: result, with: "")
        result = replace(#"\s+"#, in: result, with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " -–—"))
        if result.count > 2, let first = result.first, let last = result.last,
           "\"“'‘".contains(first), "\"”'’".contains(last) {
            result = String(result.dropFirst().dropLast())
        }
        return result.isEmpty ? text.trimmingCharacters(in: .whitespacesAndNewlines) : result
    }

    public static func read(_ title: String, artistNames: (String) async -> [String]) async -> TitleGuess {
        let parts = replace(#"\s+[-–—]\s+"#, in: title, with: "\u{1}").components(separatedBy: "\u{1}")
        guard parts.count > 1 else { return TitleGuess(song: clean(title), artist: "", isSure: false) }

        let left = clean(parts[0])
        let right = clean(parts[1])
        var extras = ""
        for part in parts.dropFirst(2).map(clean) where !part.isEmpty && !has(onlyClutter, part) {
            extras += part.hasPrefix("(") ? " \(part)" : " (\(part))"
        }

        if let artist = await knownName(left, artistNames) {
            return TitleGuess(song: right + extras, artist: artist, isSure: true)
        }
        if let artist = await knownName(right, artistNames) {
            return TitleGuess(song: left + extras, artist: artist, isSure: true)
        }
        return TitleGuess(song: right + extras, artist: left, isSure: false)
    }

    private static func knownName(_ text: String, _ artistNames: (String) async -> [String]) async -> String? {
        await artistNames(text).first { comparable($0) == comparable(text) }
    }

    private static func comparable(_ text: String) -> String {
        text.replacingOccurrences(of: "’", with: "'")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func has(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func replace(_ pattern: String, in text: String, with new: String) -> String {
        text.replacingOccurrences(of: pattern, with: new, options: [.regularExpression, .caseInsensitive])
    }
}
