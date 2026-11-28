@testable import LeikdagurCore
import Foundation
import Testing

@Suite("SharedDayStore")
struct SharedDayStoreTests {
    @Test func snapshotRoundTrips() {
        let store = SharedDayStore(fileName: "test-snapshot-\(UUID().uuidString).json")
        let snapshot = WidgetSnapshot(
            dayKey: "2026-06-17",
            fetchedAt: Date(timeIntervalSince1970: 1000),
            matches: SampleData.matches
        )
        store.write(snapshot)

        let read = store.read()
        #expect(read?.dayKey == "2026-06-17")
        #expect(read?.matches.count == SampleData.matches.count)
        #expect(read?.schemaVersion == WidgetSnapshot.currentSchemaVersion)
        #expect(read?.matches.first?.home.name == SampleData.matches.first?.home.name)
    }

    @Test func readingMissingSnapshotReturnsNil() {
        let store = SharedDayStore(fileName: "does-not-exist-\(UUID().uuidString).json")
        #expect(store.read() == nil)
    }

    @Test func roundTripsFavoritesAndFriendliesFlag() {
        let store = SharedDayStore(fileName: "test-snapshot-\(UUID().uuidString).json")
        store.write(WidgetSnapshot(dayKey: "2026-06-17", fetchedAt: Date(timeIntervalSince1970: 1000),
                                   matches: SampleData.matches,
                                   favoriteCountries: ["England", "Iceland"], hideFriendlies: false))
        let read = store.read()
        #expect(read?.favoriteCountries == ["England", "Iceland"])
        #expect(read?.hideFriendlies == false)
        #expect(read?.schemaVersion == 2)
    }

    // MARK: Scoping at write time

    @Test func scopedKeepsOnlyFavoriteCountries() {
        let snapshot = WidgetSnapshot.scoped(
            dayKey: "2026-06-17", fetchedAt: Date(timeIntervalSince1970: 1000),
            from: SampleData.matches, favoriteCountries: ["England"], hideFriendlies: true
        )
        // SampleData has 3 England, 2 Spain, 1 Iceland — only England's survive.
        #expect(snapshot.matches.map(\.id).sorted() == [1, 2, 3])
    }

    @Test func scopedDropsFriendliesOnlyWhenHiding() {
        let matches = [
            makeMatch(id: 1, leagueName: "Premier League", country: "England"),
            makeMatch(id: 2, leagueName: "Club Friendlies", country: "England"),
        ]
        let hiding = WidgetSnapshot.scoped(dayKey: "d", fetchedAt: .distantPast, from: matches,
                                           favoriteCountries: ["England"], hideFriendlies: true)
        let showing = WidgetSnapshot.scoped(dayKey: "d", fetchedAt: .distantPast, from: matches,
                                            favoriteCountries: ["England"], hideFriendlies: false)
        #expect(hiding.matches.map(\.id) == [1])
        #expect(showing.matches.map(\.id) == [1, 2])
    }

    /// The favorites list is the widget's only way to tell "no favorites set" from
    /// "favorites have no games today", so scoping the matches must not prune it.
    @Test func scopedKeepsEveryFavoriteEvenWithoutFixtures() {
        let snapshot = WidgetSnapshot.scoped(
            dayKey: "d", fetchedAt: .distantPast, from: SampleData.matches,
            favoriteCountries: ["Iceland", "Wales"], hideFriendlies: true
        )
        #expect(snapshot.matches.map(\.id) == [6])            // only Iceland plays
        #expect(snapshot.favoriteCountries == ["Iceland", "Wales"])   // sorted, both kept
    }

    /// The invariant that makes write-time scoping safe: readers project through
    /// `WidgetFixtures`, which applies the same two predicates, so a scoped snapshot
    /// and a whole-world one must render identically.
    @Test func scopingChangesNothingAReaderSees() {
        let now = Date(timeIntervalSince1970: 250)
        let favorites: Set<String> = ["England", "Iceland"]
        let scoped = WidgetSnapshot.scoped(dayKey: "d", fetchedAt: now, from: SampleData.matches,
                                           favoriteCountries: favorites, hideFriendlies: true)
        let wholeWorld = WidgetSnapshot(dayKey: "d", fetchedAt: now, matches: SampleData.matches,
                                        favoriteCountries: favorites.sorted(), hideFriendlies: true)

        #expect(WidgetFixtures.matches(scoped, now: now).map(\.id)
                == WidgetFixtures.matches(wholeWorld, now: now).map(\.id))
        #expect(WidgetFixtures.matches(scoped, country: "England", now: now).map(\.id)
                == WidgetFixtures.matches(wholeWorld, country: "England", now: now).map(\.id))
        #expect(WidgetFixtures.favoriteCountriesWithFixtures(scoped)
                == WidgetFixtures.favoriteCountriesWithFixtures(wholeWorld))
        // ...while carrying far less: 4 favorite fixtures instead of all 6.
        #expect(scoped.matches.count == 4)
        #expect(wholeWorld.matches.count == 6)
    }

    @Test func scopedOrdersFavoritesDeterministically() {
        // favoriteCountries arrives as a Set, whose iteration order varies per process;
        // sorting gives readers (and the country picker) a stable order.
        let snapshot = WidgetSnapshot.scoped(
            dayKey: "d", fetchedAt: .distantPast, from: SampleData.matches,
            favoriteCountries: ["Spain", "England", "Iceland"], hideFriendlies: true
        )
        #expect(snapshot.favoriteCountries == ["England", "Iceland", "Spain"])
    }

    @Test func decodesAV1SnapshotWithDefaults() throws {
        // A schema-1 payload predating favoriteCountries/hideFriendlies must still decode.
        let v1 = #"{"schemaVersion":1,"dayKey":"2026-06-17","fetchedAt":0,"matches":[]}"#
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(v1.utf8))
        #expect(decoded.favoriteCountries.isEmpty)
        #expect(decoded.hideFriendlies == true)
    }
}
