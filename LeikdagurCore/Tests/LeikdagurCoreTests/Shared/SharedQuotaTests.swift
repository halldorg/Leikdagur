@testable import LeikdagurCore
import Foundation
import Testing

@Suite("SharedQuota")
struct SharedQuotaTests {
    /// A throwaway, empty defaults domain so each test is hermetic.
    private func freshDefaults(_ name: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func persistsAndDerivesGreen() {
        let defaults = freshDefaults("test.sharedquota.green")
        SharedQuota.persist(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 80), into: defaults)
        #expect(SharedQuota.band(from: defaults) == .green)
    }

    @Test func derivesRedNearTheCap() {
        let defaults = freshDefaults("test.sharedquota.red")
        SharedQuota.persist(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 2), into: defaults)
        #expect(SharedQuota.band(from: defaults) == .red)
    }

    @Test func isNilUntilBothBoundsKnown() {
        let defaults = freshDefaults("test.sharedquota.partial")
        #expect(SharedQuota.band(from: defaults) == nil)
        SharedQuota.persist(QuotaSnapshot(dailyLimit: 100), into: defaults)   // remaining unknown
        #expect(SharedQuota.band(from: defaults) == nil)
    }

    /// A day that ended red must not keep the background refresh shut out after the
    /// provider's counter has reset.
    @Test func aBandFromAnEarlierProviderDayIsForgotten() {
        let defaults = freshDefaults("test.sharedquota.rollover")
        let lateEvening = Date(timeIntervalSince1970: 1_781_737_200)   // 2026-06-17 23:00 UTC
        SharedQuota.persist(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 2), into: defaults, now: lateEvening)
        #expect(SharedQuota.band(from: defaults, now: lateEvening.addingTimeInterval(30 * 60)) == .red)
        #expect(SharedQuota.band(from: defaults, now: lateEvening.addingTimeInterval(2 * 3600)) == nil)
    }

    @Test func boundsWithNoRecordedDayAreNotTrusted() {
        // Written by a build that didn't stamp the day: age unknown, so no band.
        let defaults = freshDefaults("test.sharedquota.legacy")
        defaults.set(100, forKey: "quota.dailyLimit")
        defaults.set(2, forKey: "quota.dailyRemaining")
        #expect(SharedQuota.band(from: defaults) == nil)
    }

    @Test func aPartialSnapshotDoesNotEraseAKnownBound() {
        let defaults = freshDefaults("test.sharedquota.merge")
        SharedQuota.persist(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 80), into: defaults)
        SharedQuota.persist(QuotaSnapshot(dailyRemaining: 10), into: defaults)   // limit omitted
        #expect(SharedQuota.band(from: defaults) == .amber)
    }
}
