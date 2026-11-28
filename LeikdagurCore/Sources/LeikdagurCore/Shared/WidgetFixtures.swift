import Foundation

/// Pure projection of a shared snapshot into the fixtures a widget renders. Lives in
/// the package (not the widget target) so it can be unit-tested and so the Home Screen
/// and Lock Screen widgets share one definition. Favorites and the hide-friendlies flag
/// are read from the snapshot itself — they travel with the matches, so the widget can
/// never filter against a favorites set that disagrees with the data it has.
public enum WidgetFixtures {
    /// Favorite, non-friendly fixtures from the snapshot (honoring its bundled favorites
    /// and hideFriendlies), optionally narrowed to one favorite, ordered so the games
    /// nearest `now` lead: live first, then the soonest upcoming, then most-recent
    /// finished. A `country` that isn't a favorite is ignored.
    public static func matches(_ snapshot: WidgetSnapshot?, country: String? = nil, now: Date) -> [Match] {
        guard let snapshot else { return [] }
        let favorites = Set(snapshot.favoriteCountries)
        let pool = snapshot.matches.filter {
            (!snapshot.hideFriendlies || !$0.league.isFriendly) && favorites.contains($0.league.country)
        }
        let scoped: [Match]
        if let target = effectiveCountry(snapshot, country: country) {
            scoped = pool.filter { $0.league.country == target }
        } else {
            scoped = pool
        }
        return prioritized(scoped, now: now)
    }

    /// Order for glanceable canvases: in-progress games first, then the soonest upcoming,
    /// then everything else most-recent first — so a small widget spends its rows on
    /// what's happening now and next, not the morning's results. "Upcoming" is gated on
    /// the `.scheduled` phase so a postponed/cancelled fixture (which keeps its original,
    /// often-future kickoff) can never masquerade as the next game; it just trails.
    public static func prioritized(_ matches: [Match], now: Date) -> [Match] {
        let live = matches.filter { $0.status.isLive }.sorted { $0.kickoff < $1.kickoff }
        let upcoming = matches
            .filter { $0.status.phase == .scheduled && $0.kickoff >= now }
            .sorted { $0.kickoff < $1.kickoff }
        let upcomingIDs = Set(upcoming.map(\.id))
        // The complement (not live, not genuinely-upcoming) so nothing is dropped —
        // finished, postponed, cancelled, and any future-dated PST/CANC all trail here.
        let trailing = matches
            .filter { !$0.status.isLive && !upcomingIDs.contains($0.id) }
            .sorted { $0.kickoff > $1.kickoff }
        return live + upcoming + trailing
    }

    /// The single most relevant match for tiny canvases: a live one, else the soonest
    /// *scheduled* upcoming, else the latest by kickoff. Independent of the input order.
    public static func headline(_ matches: [Match], now: Date) -> Match? {
        let live = matches
            .filter { $0.status.isLive }
            .min(by: { ($0.kickoff, $0.id) < ($1.kickoff, $1.id) })
        if let live { return live }
        let upcoming = matches
            .filter { $0.status.phase == .scheduled && $0.kickoff >= now }
            .min(by: { $0.kickoff < $1.kickoff })
        return upcoming ?? matches.max(by: { $0.kickoff < $1.kickoff })
    }

    /// Whether the snapshot is from a day other than `date` (the app hasn't refreshed
    /// today yet). A nil snapshot is treated as stale so widgets prompt a refresh rather
    /// than present a previous day — or its emptiness — as today.
    public static func isStale(_ snapshot: WidgetSnapshot?, on date: Date, timezone: TimeZone) -> Bool {
        guard let snapshot else { return true }
        return snapshot.dayKey != DayKey.string(for: date, timezone: timezone)
    }

    /// The country `matches` actually scopes to: the configured `country` only when it's
    /// one of the snapshot's favorites, otherwise `nil` (meaning "all favorites"). Lets a
    /// view label the result exactly the way the projection filtered it.
    public static func effectiveCountry(_ snapshot: WidgetSnapshot?, country: String?) -> String? {
        guard let snapshot, let country, snapshot.favoriteCountries.contains(country) else { return nil }
        return country
    }

    /// The favorite countries that actually have (non-friendly) fixtures in the snapshot —
    /// the only countries the widget's picker should offer to narrow to.
    public static func favoriteCountriesWithFixtures(_ snapshot: WidgetSnapshot?) -> [String] {
        guard let snapshot else { return [] }
        let favorites = Set(snapshot.favoriteCountries)
        let names = Set(snapshot.matches
            .filter { (!snapshot.hideFriendlies || !$0.league.isFriendly) && favorites.contains($0.league.country) }
            .map { $0.league.country })
        return names.sorted()
    }
}
