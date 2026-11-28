import Foundation

/// The rich, on-demand detail for a single fixture — events, lineups, and team
/// statistics — all hydrated from one `/fixtures?id=` call. Each section may be
/// empty (the league's coverage may not include it, or it's not available yet).
public struct MatchDetail: Sendable, Equatable {
    public var events: [MatchEvent] = []
    public var lineups: [TeamLineup] = []
    public var statistics: [TeamMatchStats] = []

    public var isEmpty: Bool { events.isEmpty && lineups.isEmpty && statistics.isEmpty }
}

/// A single timeline event (goal, card, substitution, VAR).
public struct MatchEvent: Identifiable, Sendable, Equatable {
    public var id: Int
    public var minute: Int?
    public var extraMinute: Int?
    public var teamId: Int?
    public var teamName: String?
    public var playerName: String?
    public var assistName: String?
    public var type: String      // "Goal", "Card", "subst", "Var"
    public var detail: String    // "Normal Goal", "Yellow Card", …

    /// "45'" or "45+2'" when known.
    public var minuteText: String? {
        guard let minute else { return nil }
        if let extraMinute, extraMinute > 0 { return "\(minute)+\(extraMinute)'" }
        return "\(minute)'"
    }

    /// Whether this event is a substitution.
    public var isSubstitution: Bool { type.lowercased() == "subst" }

    /// The timeline's secondary line, correctly labeled for the event type. For a
    /// substitution API-Football puts the incoming player in `playerName` and the
    /// outgoing one in `assistName`, so that name is the player coming *off* — never
    /// an assist. For a goal `assistName` really is the assist; otherwise fall back
    /// to the detail text.
    public var secondaryText: String? {
        if isSubstitution {
            if let assistName { return "off: \(assistName)" }
            return detail.isEmpty ? nil : detail
        }
        if let assistName { return "assist: \(assistName)" }
        return playerName != nil && !detail.isEmpty ? detail : nil
    }
}

/// One team's lineup for a fixture.
public struct TeamLineup: Identifiable, Sendable, Equatable {
    public var id: Int          // team id
    public var teamName: String
    public var formation: String?
    public var coachName: String?
    public var startXI: [LineupPlayer]
    public var substitutes: [LineupPlayer]
}

public struct LineupPlayer: Identifiable, Sendable, Equatable {
    public var id: Int
    public var name: String
    public var number: Int?
    public var position: String?
}

/// One team's match statistics (possession, shots, …) as display-ready pairs.
public struct TeamMatchStats: Identifiable, Sendable, Equatable {
    public var id: Int          // team id
    public var teamName: String
    public var items: [StatItem]
}

public struct StatItem: Identifiable, Sendable, Equatable {
    public var id: String       // the label, unique within a team's stat list
    public var label: String
    public var value: String
}
