import Foundation

/// What the app writes for the widget (and lock screen) to render: a day's fixtures
/// plus when they were captured. Versioned because the app and the extension update
/// independently and could be different builds.
public struct WidgetSnapshot: Codable, Sendable {
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public var dayKey: String
    public var fetchedAt: Date
    public var matches: [Match]
    /// The favorite countries the widget should scope to, captured WITH the matches so
    /// the widget filters by exactly the favorites current at write time — no separate
    /// cross-process read that could lag behind (or never arrive).
    public var favoriteCountries: [String]
    /// Whether friendlies were being hidden when this was written.
    public var hideFriendlies: Bool

    public init(dayKey: String, fetchedAt: Date, matches: [Match],
                favoriteCountries: [String] = [], hideFriendlies: Bool = true) {
        self.schemaVersion = Self.currentSchemaVersion
        self.dayKey = dayKey
        self.fetchedAt = fetchedAt
        self.matches = matches
        self.favoriteCountries = favoriteCountries
        self.hideFriendlies = hideFriendlies
    }

    /// Builds a snapshot carrying only the fixtures a widget can actually render:
    /// those in `favoriteCountries`, minus friendlies when `hideFriendlies`.
    ///
    /// A day's worldwide fixture list is ~1000–1800 matches (~525 bytes each, so
    /// 0.5–0.9 MB encoded), while every reader is a widget or complication — memory-
    /// capped processes that draw at most a handful of rows from a couple of favorite
    /// countries. Writing the whole world made each of them decode all of it to throw
    /// nearly all of it away. `WidgetFixtures` applies exactly these two predicates
    /// when it projects, so pre-applying them here changes nothing a reader sees.
    ///
    /// `favoriteCountries` is stored in full — including favorites with no fixtures
    /// today — so a reader can still tell "no favorites set" from "favorites have no
    /// games", and sorted so an unchanged day produces a byte-identical file.
    public static func scoped(
        dayKey: String,
        fetchedAt: Date,
        from matches: [Match],
        favoriteCountries: Set<String>,
        hideFriendlies: Bool
    ) -> WidgetSnapshot {
        let kept = matches.filter {
            (!hideFriendlies || !$0.league.isFriendly) && favoriteCountries.contains($0.league.country)
        }
        return WidgetSnapshot(
            dayKey: dayKey,
            fetchedAt: fetchedAt,
            matches: kept,
            favoriteCountries: favoriteCountries.sorted(),
            hideFriendlies: hideFriendlies
        )
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        dayKey = try c.decode(String.self, forKey: .dayKey)
        fetchedAt = try c.decode(Date.self, forKey: .fetchedAt)
        matches = try c.decode([Match].self, forKey: .matches)
        // Tolerate v1 snapshots written before these fields existed.
        favoriteCountries = try c.decodeIfPresent([String].self, forKey: .favoriteCountries) ?? []
        hideFriendlies = try c.decodeIfPresent(Bool.self, forKey: .hideFriendlies) ?? true
    }
}

/// Reads/writes the per-day fixtures snapshot in the shared container, coordinated
/// across processes (app ↔ widget) with `NSFileCoordinator`. The app is the writer;
/// the widget is a reader.
public struct SharedDayStore: Sendable {
    private let fileName: String

    public init(fileName: String = "day-snapshot.json") {
        self.fileName = fileName
    }

    public func write(_ snapshot: WidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        let url = SharedContainer.fileURL(fileName)
        var coordError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { dest in
            try? data.write(to: dest, options: .atomic)
        }
    }

    public func read() -> WidgetSnapshot? {
        let url = SharedContainer.fileURL(fileName)
        var result: WidgetSnapshot?
        var coordError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { src in
            guard let data = try? Data(contentsOf: src) else { return }
            let decoded = try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
            // Drop snapshots written by a newer schema we don't understand.
            if let decoded, decoded.schemaVersion <= WidgetSnapshot.currentSchemaVersion {
                result = decoded
            }
        }
        return result
    }
}
