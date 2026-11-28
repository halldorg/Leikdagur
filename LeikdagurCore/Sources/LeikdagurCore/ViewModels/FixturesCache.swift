import Foundation

/// What a session has already fetched: each day's fixtures, the country directory,
/// and match details. A `FixturesViewModel` owns one by default. Hand the same
/// instance to several view models that show the same data — the macOS menu-bar
/// panel and browser window — and whatever one of them has paid for, the others
/// read for free instead of requesting it again.
///
/// Storage only: the freshness rules stay in `FixturesViewModel`.
@MainActor
public final class FixturesCache {
    struct Day {
        var matches: [Match]
        var fetchedAt: Date
        /// The day (key) on which this was captured. A day fetched *before* its own
        /// date had ended (e.g. a future fixture list with no scores, or a
        /// still-live "today") is not yet settled, so it must not be trusted once it
        /// becomes a past day.
        var fetchedDayKey: String
    }

    struct Detail {
        var detail: MatchDetail
        var fetchedAt: Date
        /// The fixture was finished when this was fetched — nothing more will arrive.
        var isFinal: Bool
    }

    /// Per-day fixtures, keyed by `DayKey` (`yyyy-MM-dd` in the model's timezone) —
    /// the same string the request uses — so an entry always matches the day fetched.
    var days: [String: Day] = [:]
    /// Per-fixture detail. Only a finished fixture's detail is settled for the
    /// session; anything else is reused briefly, so a live match re-opened later
    /// shows its newer events.
    var details: [Int: Detail] = [:]
    /// The country directory (ISO codes for flags) — rarely changes intraday.
    var countryIndex: [String: Country] = [:]
    /// In-flight `/countries` fetch, so concurrent loads issue it once.
    var countriesTask: Task<[String: Country], Never>?

    public init() {}
}
