@testable import LeikdagurCore
import Foundation
import Testing

@Suite("API status decoding & quota")
struct APIFootballStatusTests {
    @Test func decodesAndMapsAccountStatus() throws {
        let envelope = try JSONDecoder().decode(
            APIFootballStatusEnvelope.self, from: Data(SampleJSON.statusResponse.utf8)
        )
        let status = APIFootballMapper.accountStatus(from: envelope.response)
        #expect(status.planName == "Free")
        #expect(status.accountEmail == "ada@example.com")
        #expect(status.subscriptionActive == true)
        #expect(status.requestsToday == 42)
        #expect(status.dailyLimit == 100)
    }

    @Test func errorBodyLeavesResponseNilButKeepsErrors() throws {
        // On failure `/status` returns `response: []` rather than an object.
        let json = #"{"errors":{"token":"bad"},"results":0,"response":[]}"#
        let envelope = try JSONDecoder().decode(
            APIFootballStatusEnvelope.self, from: Data(json.utf8)
        )
        #expect(envelope.response == nil)
        #expect(!envelope.errors.isEmpty)
        #expect(envelope.errors.keys == ["token"])
    }

    @Test func mapsNilResponseToEmptyStatus() {
        #expect(APIFootballMapper.accountStatus(from: nil) == APIAccountStatus())
    }

    @Test func quotaSnapshotComputesDailyUsed() {
        #expect(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 87).dailyUsed == 13)
        #expect(QuotaSnapshot(dailyRemaining: 87).dailyUsed == nil)        // no limit
        #expect(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 120).dailyUsed == 0)  // never negative
    }
}
