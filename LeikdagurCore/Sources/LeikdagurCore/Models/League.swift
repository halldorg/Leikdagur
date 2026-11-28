import Foundation

/// The competition a fixture belongs to. `country` is the display name the
/// provider attaches to the league (e.g. "England", "Iceland", "World").
public struct League: Identifiable, Hashable, Sendable, Codable {
    public var id: Int
    public var name: String
    public var country: String
    public var logoURL: URL?
    public var round: String?
    /// The season year the fixture belongs to (e.g. 2026). Prerequisite for
    /// league-season features like standings and top scorers.
    public var season: Int? = nil

    /// Whether this is a friendly/exhibition competition — "Friendlies",
    /// "Club Friendlies", "Friendlies Clubs", etc. Matched on the name because the
    /// fixtures feed doesn't carry a league type.
    public var isFriendly: Bool {
        name.range(of: "friendl", options: .caseInsensitive) != nil
    }
}
