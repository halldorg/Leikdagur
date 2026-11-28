@testable import LeikdagurCore
import Foundation
import Testing

@MainActor
@Suite("AccountStore & QuotaStore")
struct AccountStoreTests {
    @Test func refreshLoadsStatus() async {
        let service = MockFootballService()
        service.statusToReturn = APIAccountStatus(planName: "Pro", dailyLimit: 7500)
        let store = AccountStore(service: service)
        await store.refresh()
        #expect(store.status?.planName == "Pro")
        #expect(store.status?.dailyLimit == 7500)
        #expect(store.lastError == nil)
        #expect(store.isLoading == false)
    }

    @Test func refreshSurfacesError() async {
        let service = MockFootballService()
        service.statusError = .unauthorized
        let store = AccountStore(service: service)
        await store.refresh()
        #expect(store.status == nil)
        #expect(store.lastError != nil)
    }

    @Test func resetForgetsTheLoadedAccount() async {
        let service = MockFootballService()
        service.statusToReturn = APIAccountStatus(planName: "Pro")
        let store = AccountStore(service: service)
        await store.refresh()
        store.reset()
        #expect(store.status == nil)
        #expect(store.lastError == nil)
    }

    @Test func quotaStoreHoldsLatestSnapshot() {
        let store = QuotaStore()
        #expect(store.latest == nil)
        store.update(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 90))
        #expect(store.latest?.dailyRemaining == 90)
    }
}
