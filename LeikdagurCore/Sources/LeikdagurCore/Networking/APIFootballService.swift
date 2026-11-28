import Foundation

/// `FootballService` backed by API-Football v3 (https://www.api-football.com).
///
/// Uses the direct API-Sports host (`v3.football.api-sports.io`) which
/// authenticates with the `x-apisports-key` header. To go through RapidAPI
/// instead, point `baseURL` at `https://api-football-v1.p.rapidapi.com/v3` and
/// swap the auth headers in `makeRequest`.
public struct APIFootballService: FootballService {
    let baseURL: URL
    let session: URLSession
    /// Reads the current key on demand (from the Keychain) so a key entered at
    /// runtime takes effect without rebuilding the service.
    let apiKeyProvider: @Sendable () -> String?
    /// Called with the rate-limit snapshot parsed from each response's headers, so
    /// usage can be surfaced without spending extra requests. No-op by default.
    let quotaReporter: @Sendable (QuotaSnapshot) -> Void

    public init(
        baseURL: URL = URL(string: "https://v3.football.api-sports.io")!,
        session: URLSession = .shared,
        apiKeyProvider: @escaping @Sendable () -> String?,
        quotaReporter: @escaping @Sendable (QuotaSnapshot) -> Void = { _ in }
    ) {
        self.baseURL = baseURL
        self.session = session
        self.apiKeyProvider = apiKeyProvider
        self.quotaReporter = quotaReporter
    }

    /// Formats a calendar date as `yyyy-MM-dd` in the caller's timezone, matching
    /// the `timezone` query param so "today" means today where the user is. Shares
    /// `DayKey` with the view model's per-day cache so the two can't disagree.
    private static func dateString(for date: Date, timezone: TimeZone) -> String {
        DayKey.string(for: date, timezone: timezone)
    }

    // MARK: FootballService

    public func fixtures(on date: Date, timezone: TimeZone) async throws -> [Match] {
        let items: [URLQueryItem] = [
            URLQueryItem(name: "date", value: Self.dateString(for: date, timezone: timezone)),
            URLQueryItem(name: "timezone", value: timezone.identifier),
        ]
        let envelope: APIFootballEnvelope<FixtureResponseDTO> = try await get(
            path: "/fixtures", queryItems: items
        )
        return envelope.response
            .compactMap(APIFootballMapper.match(from:))
            .sorted { lhs, rhs in
                if lhs.kickoff != rhs.kickoff { return lhs.kickoff < rhs.kickoff }
                return lhs.id < rhs.id
            }
    }

    public func countries() async throws -> [Country] {
        let envelope: APIFootballEnvelope<CountryDTO> = try await get(
            path: "/countries", queryItems: []
        )
        return envelope.response.compactMap(APIFootballMapper.country(from:))
    }

    public func status() async throws -> APIAccountStatus {
        let data = try await fetchData(path: "/status", queryItems: [])
        let envelope: APIFootballStatusEnvelope
        do {
            envelope = try JSONDecoder().decode(APIFootballStatusEnvelope.self, from: data)
        } catch {
            throw APIError.decoding(error.localizedDescription)
        }
        try classify(envelope.errors)
        return APIFootballMapper.accountStatus(from: envelope.response)
    }

    public func fixtureDetail(id: Int) async throws -> MatchDetail {
        // A single-fixture query embeds events, lineups and statistics in one
        // response — four data types for one request.
        let envelope: APIFootballEnvelope<FixtureResponseDTO> = try await get(
            path: "/fixtures", queryItems: [URLQueryItem(name: "id", value: String(id))]
        )
        guard let dto = envelope.response.first else { return MatchDetail() }
        return APIFootballMapper.matchDetail(from: dto)
    }

    // MARK: Request plumbing

    private func makeRequest(path: String, queryItems: [URLQueryItem]) throws -> URLRequest {
        guard let key = apiKeyProvider(), !key.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw APIError.missingAPIKey
        }
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false
        ) else {
            throw APIError.transport("Invalid URL for \(path)")
        }
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        guard let url = components.url else {
            throw APIError.transport("Invalid URL for \(path)")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(key, forHTTPHeaderField: "x-apisports-key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func get<Item>(
        path: String, queryItems: [URLQueryItem]
    ) async throws -> APIFootballEnvelope<Item> {
        let data = try await fetchData(path: path, queryItems: queryItems)
        let envelope: APIFootballEnvelope<Item>
        do {
            envelope = try JSONDecoder().decode(APIFootballEnvelope<Item>.self, from: data)
        } catch {
            throw APIError.decoding(error.localizedDescription)
        }
        try classify(envelope.errors)
        return envelope
    }

    /// Performs the request, reports the rate-limit snapshot from the headers, and
    /// maps HTTP status codes to errors — returning the raw body to decode.
    private func fetchData(path: String, queryItems: [URLQueryItem]) async throws -> Data {
        let request = try makeRequest(path: path, queryItems: queryItems)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.transport(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse {
            if let snapshot = Self.quotaSnapshot(from: http) {
                quotaReporter(snapshot)
            }
            switch http.statusCode {
            case 200...299:
                break
            case 401, 403:
                throw APIError.unauthorized
            case 429:
                throw APIError.rateLimited(message: providerMessage(in: data))
            default:
                throw APIError.http(status: http.statusCode)
            }
        }

        return data
    }

    /// Classifies a body-level `errors` payload. API-Football surfaces plan/auth and
    /// quota problems in the body with HTTP 200, so classify on the error KEY first
    /// (most reliable — "token" for a rejected key, "requests" for quota), then fall
    /// back to message text.
    private func classify(_ errors: APIFootballErrors) throws {
        guard !errors.isEmpty else { return }
        let messages = errors.messages
        let keys = Set(errors.keys.map { $0.lowercased() })

        if keys.contains("requests")
            || messages.contains(where: { $0.localizedCaseInsensitiveContains("limit") }) {
            throw APIError.rateLimited(message: messages.joined(separator: "\n"))
        }
        if !keys.isDisjoint(with: ["token", "subscription", "plan", "access"])
            || messages.contains(where: { $0.localizedCaseInsensitiveContains("token")
                || $0.localizedCaseInsensitiveContains("subscription") }) {
            throw APIError.unauthorized
        }
        throw APIError.provider(messages: messages)
    }

    /// Parses API-Football's rate-limit headers (daily + per-minute). Returns nil
    /// when none are present, so an empty snapshot is never reported.
    private static func quotaSnapshot(from http: HTTPURLResponse) -> QuotaSnapshot? {
        func intHeader(_ name: String) -> Int? {
            http.value(forHTTPHeaderField: name)
                .flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        }
        let dailyLimit = intHeader("x-ratelimit-requests-limit")
        let dailyRemaining = intHeader("x-ratelimit-requests-remaining")
        let minuteLimit = intHeader("X-RateLimit-Limit")
        let minuteRemaining = intHeader("X-RateLimit-Remaining")

        guard dailyLimit != nil || dailyRemaining != nil
            || minuteLimit != nil || minuteRemaining != nil else { return nil }

        return QuotaSnapshot(
            dailyLimit: dailyLimit,
            dailyRemaining: dailyRemaining,
            minuteLimit: minuteLimit,
            minuteRemaining: minuteRemaining
        )
    }

    /// Best-effort extraction of a human message from an error body.
    private func providerMessage(in data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let dict = object["errors"] as? [String: Any] {
            let messages = dict.values.compactMap { $0 as? String }
            return messages.isEmpty ? nil : messages.joined(separator: "\n")
        }
        if let message = object["message"] as? String { return message }
        return nil
    }
}
