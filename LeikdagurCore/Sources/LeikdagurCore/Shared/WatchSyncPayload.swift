import Foundation

/// Everything the watch needs from the iPhone to run on its own: the API key
/// (the Keychain item has no access group, and App-Group containers don't cross
/// the phone↔watch boundary) plus the favorites scope. Bridged to/from the
/// `[String: Any]` dictionary WCSession's application context requires.
public struct WatchSyncPayload: Equatable, Sendable {
    public var apiKey: String?
    public var favoriteCountryNames: Set<String>
    public var hideFriendlies: Bool

    public init(apiKey: String?, favoriteCountryNames: Set<String>, hideFriendlies: Bool) {
        self.apiKey = apiKey
        self.favoriteCountryNames = favoriteCountryNames
        self.hideFriendlies = hideFriendlies
    }

    private enum Key {
        static let apiKey = "apiKey"
        static let favorites = "favoriteCountryNames"
        static let hideFriendlies = "hideFriendlies"
    }

    /// Deterministic (favorites sorted) so unchanged state produces an identical
    /// dictionary — WCSession skips redelivery of identical application contexts,
    /// which is exactly the semantics we want.
    public var dictionary: [String: Any] {
        var dict: [String: Any] = [
            Key.favorites: favoriteCountryNames.sorted(),
            Key.hideFriendlies: hideFriendlies,
        ]
        if let apiKey { dict[Key.apiKey] = apiKey }
        return dict
    }

    public init?(dictionary: [String: Any]) {
        guard let favorites = dictionary[Key.favorites] as? [String],
              let hideFriendlies = dictionary[Key.hideFriendlies] as? Bool else { return nil }
        self.apiKey = dictionary[Key.apiKey] as? String
        self.favoriteCountryNames = Set(favorites)
        self.hideFriendlies = hideFriendlies
    }
}
