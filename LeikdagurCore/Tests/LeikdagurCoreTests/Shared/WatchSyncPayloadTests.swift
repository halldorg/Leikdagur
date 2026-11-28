@testable import LeikdagurCore
import Foundation
import Testing

@Suite("WatchSyncPayload")
struct WatchSyncPayloadTests {
    @Test func roundTripsThroughDictionary() {
        let payload = WatchSyncPayload(apiKey: "secret-key",
                                       favoriteCountryNames: ["England", "Iceland"],
                                       hideFriendlies: false)
        #expect(WatchSyncPayload(dictionary: payload.dictionary) == payload)
    }

    @Test func roundTripsWithoutAKey() {
        let payload = WatchSyncPayload(apiKey: nil, favoriteCountryNames: [], hideFriendlies: true)
        #expect(WatchSyncPayload(dictionary: payload.dictionary) == payload)
    }

    @Test func identicalStateProducesIdenticalDictionary() {
        // WCSession skips redelivery of identical application contexts, so the
        // bridge must be deterministic (set order must not leak into the dict).
        let a = WatchSyncPayload(apiKey: "k", favoriteCountryNames: ["Spain", "England", "Iceland"], hideFriendlies: true)
        let b = WatchSyncPayload(apiKey: "k", favoriteCountryNames: ["Iceland", "England", "Spain"], hideFriendlies: true)
        #expect(NSDictionary(dictionary: a.dictionary) == NSDictionary(dictionary: b.dictionary))
    }

    @Test func rejectsAForeignDictionary() {
        #expect(WatchSyncPayload(dictionary: ["something": "else"]) == nil)
    }
}
