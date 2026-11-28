@testable import LeikdagurCore
import Foundation
import Testing

@Suite("APIFootballService request handling", .serialized)
struct APIFootballServiceTests {
    private func service(key: String? = "test-key") -> APIFootballService {
        APIFootballService(session: MockURLProtocol.session(), apiKeyProvider: { key })
    }

    /// Stubs a response, runs `fixtures`, and returns the thrown `APIError` (if any).
    private func fixturesError(_ json: String, status: Int, key: String? = "test-key") async -> APIError? {
        MockURLProtocol.setStub(.init(statusCode: status, json: json))
        do {
            _ = try await service(key: key).fixtures(on: Date(), timezone: .gmt)
            return nil
        } catch let error as APIError {
            return error
        } catch {
            return nil
        }
    }

    @Test func missingKeyFailsBeforeAnyRequest() async {
        let error = await fixturesError("{}", status: 200, key: nil)
        #expect(error?.caseName == "missingAPIKey")
    }

    @Test func decodesAndSortsFixturesOnSuccess() async throws {
        MockURLProtocol.setStub(.init(statusCode: 200, json: SampleJSON.twoFixturesUnsorted))
        let matches = try await service().fixtures(on: Date(), timezone: .gmt)
        #expect(matches.map(\.id) == [1, 2])   // sorted by kickoff: 18:00 precedes 20:00
    }

    @Test("HTTP 401/403 surface as unauthorized", arguments: [401, 403])
    func unauthorizedStatuses(status: Int) async {
        #expect(await fixturesError("{}", status: status)?.caseName == "unauthorized")
    }

    @Test func tooManyRequestsIsRateLimited() async {
        let error = await fixturesError(#"{"message":"Too many requests"}"#, status: 429)
        #expect(error?.caseName == "rateLimited")
    }

    @Test func unexpectedStatusIsHTTPError() async {
        #expect(await fixturesError("{}", status: 500)?.caseName == "http")
    }

    @Test func malformedBodyIsDecodingError() async {
        #expect(await fixturesError("{ not json", status: 200)?.caseName == "decoding")
    }

    @Test("200-with-error-body is classified by its error key",
          arguments: zip(
            [#"{"errors":{"token":"bad"},"results":0,"response":[]}"#,
             #"{"errors":{"requests":"limit reached"},"results":0,"response":[]}"#,
             #"{"errors":{"plan":"no access on free plan"},"results":0,"response":[]}"#,
             #"{"errors":{"glitch":"weird"},"results":0,"response":[]}"#],
            ["unauthorized", "rateLimited", "unauthorized", "provider"]
          ))
    func bodyErrorClassification(json: String, expected: String) async {
        #expect(await fixturesError(json, status: 200)?.caseName == expected)
    }

    // MARK: status + quota

    @Test func statusReturnsMappedAccount() async throws {
        MockURLProtocol.setStub(.init(statusCode: 200, json: SampleJSON.statusResponse))
        let status = try await service().status()
        #expect(status.planName == "Free")
        #expect(status.dailyLimit == 100)
        #expect(status.requestsToday == 42)
        #expect(status.accountEmail == "ada@example.com")
    }

    @Test func rejectedKeyOnStatusIsUnauthorized() async {
        MockURLProtocol.setStub(.init(statusCode: 200, json: #"{"errors":{"token":"bad"},"results":0,"response":[]}"#))
        var thrown: APIError?
        do { _ = try await service().status() } catch let error as APIError { thrown = error } catch {}
        #expect(thrown?.caseName == "unauthorized")
    }

    @Test func reportsQuotaFromResponseHeaders() async throws {
        MockURLProtocol.setStub(.init(
            statusCode: 200,
            json: SampleJSON.twoFixturesUnsorted,
            headers: [
                "x-ratelimit-requests-limit": "100",
                "x-ratelimit-requests-remaining": "87",
                "X-RateLimit-Limit": "10",
                "X-RateLimit-Remaining": "9",
            ]
        ))
        let box = QuotaBox()
        let service = APIFootballService(
            session: MockURLProtocol.session(),
            apiKeyProvider: { "k" },
            quotaReporter: { box.set($0) }
        )
        _ = try await service.fixtures(on: Date(), timezone: .gmt)
        #expect(box.value?.dailyLimit == 100)
        #expect(box.value?.dailyRemaining == 87)
        #expect(box.value?.dailyUsed == 13)
        #expect(box.value?.minuteRemaining == 9)
    }

    @Test func reportsNoQuotaWithoutHeaders() async throws {
        MockURLProtocol.setStub(.init(statusCode: 200, json: SampleJSON.twoFixturesUnsorted))
        let box = QuotaBox()
        let service = APIFootballService(
            session: MockURLProtocol.session(),
            apiKeyProvider: { "k" },
            quotaReporter: { box.set($0) }
        )
        _ = try await service.fixtures(on: Date(), timezone: .gmt)
        #expect(box.value == nil)
    }

    @Test func fixtureDetailHydratesEventsLineupsStatsInOneCall() async throws {
        MockURLProtocol.setStub(.init(statusCode: 200, json: SampleJSON.fixtureDetail))
        let detail = try await service().fixtureDetail(id: 12345)
        #expect(detail.events.count == 2)
        #expect(detail.lineups.count == 2)
        #expect(detail.statistics.count == 2)
        #expect(!detail.isEmpty)
    }
}
