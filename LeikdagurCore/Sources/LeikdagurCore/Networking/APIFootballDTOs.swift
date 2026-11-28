import Foundation

// MARK: - Envelope

/// API-Football wraps every payload in `{ get, parameters, errors, results, paging, response }`.
struct APIFootballEnvelope<Item: Decodable & Sendable>: Decodable, Sendable {
    let results: Int
    let errors: APIFootballErrors
    let response: [Item]
}

/// `errors` is `[]` on success but an object like `{"token":"..."}` or
/// `{"requests":"..."}` on failure (returned with HTTP 200). We keep the entry
/// *keys* — not just the human messages — because API-Football encodes the error
/// category in the key (`token` → auth, `requests` → quota), which is the most
/// reliable signal for classifying the failure.
struct APIFootballErrors: Decodable, Sendable {
    /// Raw entry keys (e.g. "token", "requests", "plan"). Empty for the array form.
    let keys: [String]
    /// Human-readable messages for display.
    let messages: [String]

    var isEmpty: Bool { messages.isEmpty }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let dict = try? container.decode([String: String].self) {
            let sorted = dict.sorted { $0.key < $1.key }
            keys = sorted.map(\.key)
            messages = sorted.map { $0.value.isEmpty ? $0.key : $0.value }
        } else if let arr = try? container.decode([String].self) {
            // `errors: []` on success, or a plain array of messages.
            keys = []
            messages = arr
        } else if let raw = try? container.decode(JSONValue.self), !raw.isNull {
            // Unknown, non-empty shape — surface it rather than silently treating
            // the call as a success and dropping a real failure on the floor.
            keys = []
            messages = ["Unexpected error payload: \(raw.description)"]
        } else {
            keys = []
            messages = []
        }
    }
}

/// Minimal decoder for an arbitrary JSON node, used only to stringify an
/// unrecognized `errors` payload so failures are never silently swallowed.
indirect enum JSONValue: Decodable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    var isNull: Bool { if case .null = self { return true } else { return false } }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let d = try? c.decode(Double.self) {
            self = .number(d)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else if let a = try? c.decode([JSONValue].self) {
            self = .array(a)
        } else if let o = try? c.decode([String: JSONValue].self) {
            self = .object(o)
        } else {
            self = .null
        }
    }

    var description: String {
        switch self {
        case .null: return "null"
        case .bool(let b): return String(b)
        case .number(let n): return String(n)
        case .string(let s): return s
        case .array(let a): return "[" + a.map(\.description).joined(separator: ", ") + "]"
        case .object(let o):
            return "{" + o.sorted { $0.key < $1.key }
                .map { "\($0.key): \($0.value.description)" }
                .joined(separator: ", ") + "}"
        }
    }
}

// MARK: - /fixtures

struct FixtureResponseDTO: Decodable, Sendable {
    let fixture: FixtureDTO
    let league: LeagueDTO
    let teams: TeamsDTO
    let goals: GoalsDTO
    // Embedded only in single-fixture (/fixtures?id=) responses; nil for date queries.
    let events: [FixtureEventDTO]?
    let lineups: [LineupDTO]?
    let statistics: [TeamStatisticsDTO]?
}

struct FixtureDTO: Decodable, Sendable {
    let id: Int
    let date: String          // ISO-8601 with offset, e.g. "2026-06-13T19:00:00+00:00"
    let timestamp: Int?       // epoch seconds — fallback when `date` won't parse
    let timezone: String?
    let venue: VenueDTO?
    let status: StatusDTO
}

struct VenueDTO: Decodable, Sendable {
    let id: Int?
    let name: String?
    let city: String?
}

struct StatusDTO: Decodable, Sendable {
    let long: String?
    let short: String?
    let elapsed: Int?
}

struct LeagueDTO: Decodable, Sendable {
    let id: Int
    let name: String?
    let country: String?
    let logo: String?
    let flag: String?
    let season: Int?
    let round: String?
}

struct TeamsDTO: Decodable, Sendable {
    let home: TeamDTO
    let away: TeamDTO
}

struct TeamDTO: Decodable, Sendable {
    let id: Int?
    let name: String?
    let logo: String?
    let winner: Bool?
}

struct GoalsDTO: Decodable, Sendable {
    let home: Int?
    let away: Int?
}

// MARK: - Fixture detail (embedded in /fixtures?id=)

struct FixtureEventDTO: Decodable, Sendable {
    let time: EventTimeDTO?
    let team: TeamDTO?
    let player: PlayerRefDTO?
    let assist: PlayerRefDTO?
    let type: String?
    let detail: String?
}

struct EventTimeDTO: Decodable, Sendable {
    let elapsed: Int?
    let extra: Int?
}

struct PlayerRefDTO: Decodable, Sendable {
    let id: Int?
    let name: String?
}

struct LineupDTO: Decodable, Sendable {
    let team: TeamDTO?
    let formation: String?
    let startXI: [LineupSlotDTO]?
    let substitutes: [LineupSlotDTO]?
    let coach: CoachDTO?
}

struct LineupSlotDTO: Decodable, Sendable {
    let player: LineupPlayerDTO?
}

struct LineupPlayerDTO: Decodable, Sendable {
    let id: Int?
    let name: String?
    let number: Int?
    let pos: String?
    let grid: String?
}

struct CoachDTO: Decodable, Sendable {
    let id: Int?
    let name: String?
}

struct TeamStatisticsDTO: Decodable, Sendable {
    let team: TeamDTO?
    let statistics: [StatItemDTO]?
}

struct StatItemDTO: Decodable, Sendable {
    let type: String?
    let value: JSONValue?
}

// MARK: - /countries

struct CountryDTO: Decodable, Sendable {
    let name: String?
    let code: String?
    let flag: String?
}

// MARK: - /status

/// `/status` wraps a single object in `response` on success, but (like every other
/// endpoint) returns `response: []` on failure — so `response` is decoded leniently
/// and the failure is surfaced through `errors`.
struct APIFootballStatusEnvelope: Decodable, Sendable {
    let errors: APIFootballErrors
    let response: StatusResponseDTO?

    enum CodingKeys: String, CodingKey { case errors, response }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        errors = try container.decode(APIFootballErrors.self, forKey: .errors)
        // nil when `response` is the `[]` error form rather than an object.
        response = try? container.decode(StatusResponseDTO.self, forKey: .response)
    }
}

struct StatusResponseDTO: Decodable, Sendable {
    let account: AccountDTO?
    let subscription: SubscriptionDTO?
    let requests: RequestsDTO?
}

struct AccountDTO: Decodable, Sendable {
    let firstname: String?
    let lastname: String?
    let email: String?
}

struct SubscriptionDTO: Decodable, Sendable {
    let plan: String?
    let end: String?
    let active: Bool?
}

struct RequestsDTO: Decodable, Sendable {
    let current: Int?
    let limitDay: Int?

    enum CodingKeys: String, CodingKey {
        case current
        case limitDay = "limit_day"
    }
}
