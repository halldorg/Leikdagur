import Foundation

/// Provider-agnostic match status. Keeps the raw short/long codes around so the
/// UI can show exact provider wording, while `phase` gives a stable enum to
/// branch on regardless of which provider we map from.
public struct MatchStatus: Hashable, Sendable, Codable {
    public enum Phase: Hashable, Sendable {
        case scheduled
        case live
        case halftime
        case finished
        case postponed
        case cancelled
        case suspended
        case unknown
    }

    public var short: String
    public var long: String
    public var elapsed: Int?

    public var phase: Phase { Self.phase(forShortCode: short) }

    /// Live in the "ball is in play or paused mid-match" sense.
    public var isLive: Bool { phase == .live || phase == .halftime }

    /// Whether a scoreline is meaningful yet (anything past kickoff).
    public var hasStarted: Bool {
        switch phase {
        case .scheduled, .postponed, .cancelled: return false
        case .live, .halftime, .finished, .suspended, .unknown: return true
        }
    }

    /// Maps API-Football v3 `fixture.status.short` codes to a phase.
    public static func phase(forShortCode code: String) -> Phase {
        switch code.uppercased() {
        case "TBD", "NS":
            return .scheduled
        case "1H", "2H", "ET", "BT", "P", "LIVE", "INT":
            return .live
        case "HT":
            return .halftime
        case "FT", "AET", "PEN", "AWD", "WO", "ABD":
            // AWD/WO carry a decided result; ABD kept its score at abandonment.
            // Treat all as finished so the score and winner highlight show.
            return .finished
        case "SUSP":
            return .suspended
        case "PST":
            return .postponed
        case "CANC":
            return .cancelled
        default:
            return .unknown
        }
    }
}
