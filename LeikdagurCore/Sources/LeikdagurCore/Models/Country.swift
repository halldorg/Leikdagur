import Foundation

/// A provider-agnostic country, as surfaced by the fixtures feed.
///
/// `code` is an ISO 3166-1 alpha-2 code when the provider gives us one
/// (e.g. "GB", "IS"). It can be `nil` or non-standard for entries like
/// "World" or the UK home nations, in which case we fall back to a globe.
public struct Country: Identifiable, Hashable, Sendable, Codable {
    public var name: String
    public var code: String?

    /// Stable identity for `List` selection — the display name is unique in the feed.
    public var id: String { name }

    /// A 🇮🇸-style emoji flag derived from a 2-letter ISO code, or a globe fallback.
    public var flagEmoji: String { Self.flagEmoji(for: code) }

    public static func flagEmoji(for code: String?) -> String {
        guard let code, code.count == 2 else { return "🌍" }
        let upper = code.uppercased()
        var scalars = String.UnicodeScalarView()
        for unicode in upper.unicodeScalars {
            // Regional indicator symbols live at 0x1F1E6 ("A") … 0x1F1FF ("Z").
            guard ("A"..."Z").contains(Character(unicode)),
                  let scalar = Unicode.Scalar(0x1F1E6 - 65 + unicode.value) else {
                return "🌍"
            }
            scalars.append(scalar)
        }
        return String(scalars)
    }
}
