@testable import LeikdagurCore
import Foundation

/// In-memory `FootballService` for view-model tests. Each test stages the matches
/// and country directory a load should see, can force typed errors, and exposes
/// call counts so tests can assert the request-frugal behaviour (e.g. switching
/// country issues no new fetch).
///
/// `@unchecked Sendable` is sound here: the view model only ever reaches the mock
/// across `await` boundaries, one serialized load at a time, so accesses are
/// strictly ordered and never concurrent.
final class MockFootballService: FootballService, @unchecked Sendable {
    var fixturesToReturn: [Match] = []
    /// Optional per-day fixtures, keyed by `DayKey` in the request's timezone. When
    /// set, overrides `fixturesToReturn` so paging tests can stage a different day
    /// per date (a missing key returns an empty day).
    var fixturesByDateKey: [String: [Match]]?
    var countriesToReturn: [Country] = []
    var statusToReturn = APIAccountStatus()
    var detailToReturn = MatchDetail()
    var fixturesError: APIError?
    var countriesError: APIError?
    var statusError: APIError?
    var detailError: APIError?

    /// If set, `fixtures(on:)` awaits this before returning — lets a test hold a
    /// load in-flight to exercise cancellation.
    var fixturesGate: (@Sendable () async -> Void)?

    private(set) var fixturesCallCount = 0
    private(set) var countriesCallCount = 0
    private(set) var statusCallCount = 0
    private(set) var fixtureDetailCallCount = 0
    /// The `DayKey`s requested, in call order — lets tests assert which days hit the
    /// network (and which were served from the view model's cache).
    private(set) var requestedDateKeys: [String] = []

    func fixtures(on date: Date, timezone: TimeZone) async throws -> [Match] {
        fixturesCallCount += 1
        requestedDateKeys.append(DayKey.string(for: date, timezone: timezone))
        if let fixturesGate { await fixturesGate() }
        if let fixturesError { throw fixturesError }
        if let fixturesByDateKey {
            return fixturesByDateKey[DayKey.string(for: date, timezone: timezone)] ?? []
        }
        return fixturesToReturn
    }

    func countries() async throws -> [Country] {
        countriesCallCount += 1
        if let countriesError { throw countriesError }
        return countriesToReturn
    }

    func status() async throws -> APIAccountStatus {
        statusCallCount += 1
        if let statusError { throw statusError }
        return statusToReturn
    }

    func fixtureDetail(id: Int) async throws -> MatchDetail {
        fixtureDetailCallCount += 1
        if let detailError { throw detailError }
        return detailToReturn
    }
}

/// A one-shot async gate: `wait()` suspends until `open()` is called (or returns
/// immediately if already open). Lets a test pin a mock call mid-flight.
actor Gate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var isOpen = false

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func open() {
        isOpen = true
        continuation?.resume()
        continuation = nil
    }
}

/// Thread-safe capture for the service's `quotaReporter`, which fires off the main
/// actor during a request.
final class QuotaBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: QuotaSnapshot?

    func set(_ snapshot: QuotaSnapshot) {
        lock.lock(); defer { lock.unlock() }
        stored = snapshot
    }

    var value: QuotaSnapshot? {
        lock.lock(); defer { lock.unlock() }
        return stored
    }
}

/// Stubs `URLSession` so `APIFootballService`'s real request building, status-code
/// handling, JSON decoding, and error classification run end-to-end without a
/// network. The suite that uses it is `.serialized` because the stub is shared.
final class MockURLProtocol: URLProtocol {
    struct Stub: Sendable {
        let statusCode: Int
        let data: Data
        let headers: [String: String]
        init(statusCode: Int, json: String, headers: [String: String] = [:]) {
            self.statusCode = statusCode
            self.data = Data(json.utf8)
            self.headers = headers
        }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var _stub: Stub?

    static func setStub(_ stub: Stub?) {
        lock.lock(); defer { lock.unlock() }
        _stub = stub
    }

    private static func currentStub() -> Stub {
        lock.lock(); defer { lock.unlock() }
        return _stub ?? Stub(statusCode: 200, json: "{}")
    }

    /// An ephemeral session routed through this protocol.
    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let client else { return }
        let stub = Self.currentStub()
        if let url = request.url,
           let response = HTTPURLResponse(
               url: url,
               statusCode: stub.statusCode,
               httpVersion: "HTTP/1.1",
               headerFields: ["Content-Type": "application/json"].merging(stub.headers) { _, new in new }
           ) {
            client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client.urlProtocol(self, didLoad: stub.data)
        client.urlProtocolDidFinishLoading(self)
    }
}
