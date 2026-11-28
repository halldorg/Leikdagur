@testable import LeikdagurCore
import Foundation
import Testing

@Suite("SharedFavorites")
struct SharedFavoritesTests {
    private func freshDefaults(_ name: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func roundTripsTheFavoriteSet() {
        let defaults = freshDefaults("test.sharedfavorites.roundtrip")
        SharedFavorites.persist(["England", "Spain"], into: defaults)
        #expect(SharedFavorites.read(from: defaults) == ["England", "Spain"])
    }

    @Test func isEmptyWhenNothingPersisted() {
        let defaults = freshDefaults("test.sharedfavorites.empty")
        #expect(SharedFavorites.read(from: defaults).isEmpty)
    }

    @Test func persistOverwritesThePreviousSet() {
        let defaults = freshDefaults("test.sharedfavorites.overwrite")
        SharedFavorites.persist(["England", "Spain"], into: defaults)
        SharedFavorites.persist(["Iceland"], into: defaults)
        #expect(SharedFavorites.read(from: defaults) == ["Iceland"])
    }
}
