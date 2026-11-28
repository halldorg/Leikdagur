import Foundation

/// A single fixture, normalised away from any one provider's JSON shape.
public struct Match: Identifiable, Hashable, Sendable, Codable {
    public var id: Int
    public var kickoff: Date
    public var status: MatchStatus
    public var league: League
    public var home: Team
    public var away: Team
    public var homeGoals: Int?
    public var awayGoals: Int?
    public var venueName: String?
    public var venueCity: String?

    /// "2 - 1" once the match has started and the provider has goals, otherwise
    /// `nil` (UI shows kickoff time). Requiring at least one non-nil goal avoids
    /// fabricating "0 - 0" for suspended/unknown fixtures with no score yet.
    public var scoreText: String? {
        guard status.hasStarted, homeGoals != nil || awayGoals != nil else { return nil }
        return "\(homeGoals ?? 0) - \(awayGoals ?? 0)"
    }

    public enum Outcome { case home, away, draw, undecided }

    public var outcome: Outcome {
        guard status.phase == .finished, let h = homeGoals, let a = awayGoals else {
            return .undecided
        }
        if h > a { return .home }
        if a > h { return .away }
        return .draw
    }
}
