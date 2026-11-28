@testable import LeikdagurCore
import Foundation
import Testing

@Suite("WidgetFixtures")
struct WidgetFixturesTests {
    /// Before every SampleData kickoff (100–400), so those fixtures read as "upcoming".
    private let now = Date(timeIntervalSince1970: 0)

    private func snapshot(_ matches: [Match], favorites: [String], hideFriendlies: Bool = true) -> WidgetSnapshot {
        WidgetSnapshot(dayKey: "2026-06-17", fetchedAt: Date(timeIntervalSince1970: 0),
                       matches: matches, favoriteCountries: favorites, hideFriendlies: hideFriendlies)
    }

    @Test func scopesToFavoriteCountriesOnly() {
        // SampleData spans England, Spain, Iceland.
        let result = WidgetFixtures.matches(snapshot(SampleData.matches, favorites: ["England", "Iceland"]), now: now)
        #expect(Set(result.map(\.league.country)) == ["England", "Iceland"])
        #expect(!result.contains { $0.league.country == "Spain" })
    }

    @Test func emptyFavoritesShowsNothing() {
        #expect(WidgetFixtures.matches(snapshot(SampleData.matches, favorites: []), now: now).isEmpty)
    }

    @Test func nilSnapshotShowsNothing() {
        #expect(WidgetFixtures.matches(nil, now: now).isEmpty)
    }

    @Test func dropsFriendliesForFavoritesByDefault() {
        let snap = snapshot([
            makeMatch(id: 1, country: "England"),
            makeMatch(id: 2, leagueName: "Club Friendlies", country: "England"),
        ], favorites: ["England"])
        #expect(WidgetFixtures.matches(snap, now: now).map(\.id) == [1])
    }

    @Test func showsFriendliesForFavoritesWhenHideIsOff() {
        let snap = snapshot([
            makeMatch(id: 1, country: "England", kickoff: 100),
            makeMatch(id: 2, leagueName: "Club Friendlies", country: "England", kickoff: 200),
        ], favorites: ["England"], hideFriendlies: false)
        #expect(Set(WidgetFixtures.matches(snap, now: now).map(\.id)) == [1, 2])
    }

    @Test func aConfiguredFavoriteNarrowsWithinFavorites() {
        let result = WidgetFixtures.matches(
            snapshot(SampleData.matches, favorites: ["England", "Iceland"]), country: "Iceland", now: now
        )
        #expect(Set(result.map(\.league.country)) == ["Iceland"])
    }

    @Test func aNonFavoriteCountryConfigIsIgnored() {
        // Spain isn't a favorite — picking it must not surface Spain; fall back to favorites.
        let result = WidgetFixtures.matches(
            snapshot(SampleData.matches, favorites: ["England"]), country: "Spain", now: now
        )
        #expect(Set(result.map(\.league.country)) == ["England"])
    }

    @Test func effectiveCountryGatesOnFavorite() {
        let snap = snapshot([], favorites: ["England"])
        #expect(WidgetFixtures.effectiveCountry(snap, country: "England") == "England")
        #expect(WidgetFixtures.effectiveCountry(snap, country: "Spain") == nil)
        #expect(WidgetFixtures.effectiveCountry(snap, country: nil) == nil)
        #expect(WidgetFixtures.effectiveCountry(nil, country: "England") == nil)
    }

    @Test func favoriteCountriesWithFixturesListsOnlyFavoritesPresentSorted() {
        let snap = snapshot(SampleData.matches, favorites: ["England", "Iceland", "Brazil"])
        // Brazil has no fixtures in the snapshot → excluded; result is sorted.
        #expect(WidgetFixtures.favoriteCountriesWithFixtures(snap) == ["England", "Iceland"])
    }

    // MARK: Ordering — "the games next to the current time"

    @Test func prioritizesLiveThenSoonestUpcomingThenMostRecentFinished() {
        let now = Date(timeIntervalSince1970: 1000)
        let finishedEarly = makeMatch(id: 1, country: "England", kickoff: 100, short: "FT")
        let finishedLate = makeMatch(id: 2, country: "England", kickoff: 800, short: "FT")
        let live = makeMatch(id: 3, country: "England", kickoff: 950, short: "1H")
        let soon = makeMatch(id: 4, country: "England", kickoff: 1200, short: "NS")
        let later = makeMatch(id: 5, country: "England", kickoff: 2000, short: "NS")
        let snap = snapshot([finishedEarly, finishedLate, live, soon, later], favorites: ["England"])
        // live (3), then upcoming ascending (4, 5), then finished most-recent-first (2, 1).
        #expect(WidgetFixtures.matches(snap, now: now).map(\.id) == [3, 4, 5, 2, 1])
    }

    @Test func headlinePrefersLiveThenUpcomingThenMostRecent() {
        let now = Date(timeIntervalSince1970: 1000)
        let live = makeMatch(id: 1, country: "England", kickoff: 500, short: "1H")
        let upcoming = makeMatch(id: 2, country: "England", kickoff: 2000, short: "NS")
        let past = makeMatch(id: 3, country: "England", kickoff: 100, short: "FT")
        #expect(WidgetFixtures.headline([past, upcoming, live], now: now)?.id == 1)   // live wins
        #expect(WidgetFixtures.headline([past, upcoming], now: now)?.id == 2)         // soonest upcoming
        #expect(WidgetFixtures.headline([past], now: now)?.id == 3)                   // most recent
    }

    @Test func postponedOrCancelledFutureKickoffNeverLeadsAsUpcoming() {
        let now = Date(timeIntervalSince1970: 1000)
        let scheduled = makeMatch(id: 1, country: "England", kickoff: 1500, short: "NS")
        let postponed = makeMatch(id: 2, country: "England", kickoff: 1200, short: "PST")
        let cancelled = makeMatch(id: 3, country: "England", kickoff: 1300, short: "CANC")
        let ordered = WidgetFixtures.matches(snapshot([postponed, cancelled, scheduled], favorites: ["England"]), now: now)
        // The genuine scheduled fixture leads despite a later kickoff; PST/CANC trail.
        #expect(ordered.first?.id == 1)
        #expect(WidgetFixtures.headline(ordered, now: now)?.id == 1)
        #expect(Set(ordered.map(\.id)) == [1, 2, 3])   // nothing dropped
    }

    // MARK: Live-minute freshness

    @Test func aLiveMinuteIsCurrentOnlyBrieflyAfterTheSnapshot() {
        // The helper's snapshot is captured at t = 0.
        let snap = snapshot([makeMatch(id: 1, country: "England", kickoff: 0, short: "2H")], favorites: ["England"])
        #expect(WidgetFixtures.liveMinuteIsCurrent(snap, now: Date(timeIntervalSince1970: 120)))
        #expect(!WidgetFixtures.liveMinuteIsCurrent(snap, now: Date(timeIntervalSince1970: 301)))
        #expect(!WidgetFixtures.liveMinuteIsCurrent(nil, now: now))
    }

    @Test func liveMinuteExpiryGivesATimelineItsFlipPoint() {
        let live = snapshot([makeMatch(id: 1, country: "England", kickoff: 0, short: "2H")], favorites: ["England"])
        #expect(WidgetFixtures.liveMinuteExpiry(live, now: Date(timeIntervalSince1970: 60))
            == Date(timeIntervalSince1970: WidgetFixtures.liveMinuteLifetime))
        #expect(WidgetFixtures.liveMinuteExpiry(live, now: Date(timeIntervalSince1970: 400)) == nil)   // already past

        let quiet = snapshot([makeMatch(id: 2, country: "England", kickoff: 0, short: "FT")], favorites: ["England"])
        #expect(WidgetFixtures.liveMinuteExpiry(quiet, now: now) == nil)                              // nothing to flip
        #expect(WidgetFixtures.liveMinuteExpiry(nil, now: now) == nil)
    }

    @Test func loadedAtTextCarriesTheTimeTheSnapshotWasLoaded() {
        let tz = TimeZone(identifier: "UTC")!
        let snap = snapshot([], favorites: ["England"])
        #expect(WidgetFixtures.loadedAtText(snap, timezone: tz)
            == "↻ " + DisplayFormat.kickoffTime(Date(timeIntervalSince1970: 0), timezone: tz))
        #expect(WidgetFixtures.loadedAtText(nil, timezone: tz) == nil)
    }

    @Test func isStaleDetectsADifferentDayAndNil() {
        let tz = TimeZone(identifier: "UTC")!
        let day = Date(timeIntervalSince1970: 1_782_000_000)
        let nextDay = day.addingTimeInterval(86_400)
        let snap = WidgetSnapshot(dayKey: DayKey.string(for: day, timezone: tz),
                                  fetchedAt: day, matches: [], favoriteCountries: ["England"])
        #expect(WidgetFixtures.isStale(snap, on: day, timezone: tz) == false)
        #expect(WidgetFixtures.isStale(snap, on: nextDay, timezone: tz) == true)
        #expect(WidgetFixtures.isStale(nil, on: day, timezone: tz) == true)
    }
}
