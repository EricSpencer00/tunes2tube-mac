import Foundation

/// One track in the famousmoji.com catalog. Keys mirror the site's `catalog.js`.
struct MojiTrack: Decodable, Hashable {
    let title: String
    /// Not unique: some releases repeat numbers.
    let number: Int
    /// YouTube video id. When it is nil the site can only play a 30-second preview.
    let youtubeID: String?

    var isOnYouTube: Bool { !(youtubeID ?? "").isEmpty }

    private enum CodingKeys: String, CodingKey {
        case title = "n", number = "no", youtubeID = "yt"
    }
}

struct MojiRelease: Decodable, Hashable, Identifiable {
    let id: Int
    let title: String
    let year: String
    let art: URL
    let tracks: [MojiTrack]

    var missingFromYouTube: Int { tracks.filter { !$0.isOnYouTube }.count }

    private enum CodingKeys: String, CodingKey {
        case id, title = "t", year, art, tracks
    }
}

enum FamousMojiError: LocalizedError {
    case badResponse
    case unreadableCatalog
    case badCover

    var errorDescription: String? {
        switch self {
        case .badResponse: return "famousmoji.com didn't respond as expected. Try again later."
        case .unreadableCatalog: return "Couldn't read the famousmoji.com catalog. Its format may have changed."
        case .badCover: return "Couldn't download the cover for this release."
        }
    }
}

enum FamousMojiCatalog {
    static let artist = "Famous Moji"
    static let url = URL(string: "https://famousmoji.com/catalog.js")!

    /// `catalog.js` is a script, not JSON: `const C=[…];` followed by site code.
    /// The array itself is valid JSON, so cut it out and decode it. Nothing is executed.
    static func parse(_ script: String) throws -> [MojiRelease] {
        guard let start = script.range(of: #"const\s+C\s*=\s*(?=\[)"#, options: .regularExpression)?.upperBound,
              let json = leadingArray(in: script[start...]),
              let releases = try? JSONDecoder().decode([MojiRelease].self, from: Data(json.utf8)),
              !releases.isEmpty
        else { throw FamousMojiError.unreadableCatalog }
        return releases
    }

    /// Returns the bracket-balanced array at the start of `text`, ignoring brackets in strings.
    private static func leadingArray(in text: Substring) -> Substring? {
        let bytes = text.utf8
        var depth = 0
        var inString = false
        var escaped = false
        for index in bytes.indices {
            let byte = bytes[index]
            if inString {
                if escaped {
                    escaped = false
                } else if byte == UInt8(ascii: "\\") {
                    escaped = true
                } else if byte == UInt8(ascii: "\"") {
                    inString = false
                }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""): inString = true
            case UInt8(ascii: "["): depth += 1
            case UInt8(ascii: "]"):
                depth -= 1
                if depth == 0 { return text[...index] }
            default: break
            }
        }
        return nil
    }

    /// Finds the track an audio file belongs to by name, e.g. `03 - Last Page.wav`.
    /// Returns nil rather than guessing; the user can assign the track by hand.
    static func match(fileName: String, in release: MojiRelease) -> MojiTrack? {
        let base = (fileName as NSString).deletingPathExtension
        func tracks(named name: String) -> [MojiTrack] {
            let key = normalize(name)
            return key.isEmpty ? [] : release.tracks.filter { normalize($0.title) == key }
        }

        // The full name goes first: titles such as "4 5 Example" start with digits.
        let exact = tracks(named: base)
        if !exact.isEmpty { return exact.count == 1 ? exact[0] : nil }

        var name = base
        var number: Int?
        let artistPrefix = #"^\s*famous\s*moji\s*[-–—_]\s*"#
        let numberPrefix = #"^\s*\d{1,2}\s*[-–—_.)\s]\s*"#
        for prefix in [artistPrefix, numberPrefix, artistPrefix] {
            guard let range = name.range(of: prefix, options: [.regularExpression, .caseInsensitive]) else { continue }
            if prefix == numberPrefix { number = Int(name[range].filter(\.isNumber)) }
            name.removeSubrange(range)
            let found = tracks(named: name)
            if found.isEmpty { continue }
            // The title decides. The file's number only separates tracks that share a title.
            let candidates = found.count == 1 ? found : found.filter { $0.number == number }
            return candidates.count == 1 ? candidates[0] : nil
        }
        return nil
    }

    /// Lowercases and drops punctuation and spaces. Marks are kept, because they
    /// carry meaning in the catalog's Tamil and Japanese titles.
    private static func normalize(_ name: String) -> String {
        let kept = name.precomposedStringWithCanonicalMapping.lowercased()
            .unicodeScalars.filter(CharacterSet.alphanumerics.contains)
        return String(String.UnicodeScalarView(kept))
    }
}
