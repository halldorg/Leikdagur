import LeikdagurCore
import SwiftUI

/// One fixture as a list row: a status/kickoff badge on the left, home and away
/// stacked so each name gets a full line on narrow iPhones.
struct MatchRow: View {
    let match: Match
    let timezone: TimeZone

    var body: some View {
        HStack(spacing: 12) {
            Text(badgeText)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(badgeColor)
                .frame(width: 52, alignment: .leading)

            VStack(spacing: 6) {
                teamLine(match.home, goals: match.homeGoals, isWinner: match.outcome == .home)
                teamLine(match.away, goals: match.awayGoals, isWinner: match.outcome == .away)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func teamLine(_ team: Team, goals: Int?, isWinner: Bool) -> some View {
        HStack(spacing: 8) {
            CrestImage(url: team.logoURL, size: 20)
            Text(team.name)
                .font(.callout.weight(isWinner ? .semibold : .regular))
                .lineLimit(1)
            Spacer(minLength: 6)
            if match.status.hasStarted, let goals {
                Text("\(goals)")
                    .font(.callout.weight(.semibold).monospacedDigit())
                    .foregroundStyle(isWinner ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            }
        }
    }

    private var badgeText: String {
        switch match.status.phase {
        case .scheduled: return DisplayFormat.kickoffTime(match.kickoff, timezone: timezone)
        case .live: return match.status.elapsed.map { "\($0)'" } ?? "LIVE"
        case .halftime: return "HT"
        case .finished: return match.status.short
        case .postponed: return "PST"
        case .suspended: return "SUSP"
        case .cancelled: return match.status.short
        case .unknown: return match.status.short
        }
    }

    private var badgeColor: Color {
        switch match.status.phase {
        case .live, .halftime: return .green
        case .finished: return .secondary
        case .scheduled: return .accentColor
        case .postponed, .suspended: return .orange
        case .cancelled: return .red
        case .unknown: return .secondary
        }
    }
}
