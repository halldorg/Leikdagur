import LeikdagurCore
import SwiftUI

/// One match, full-screen: big scoreline, status, and the where/when. Renders
/// entirely from data the board already fetched — no extra API spend.
struct WatchMatchDetailView: View {
    let match: Match

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                VStack(spacing: 2) {
                    Text(match.league.name)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let round = match.league.round {
                        Text(round)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                team(match.home.name, goals: match.homeGoals, winner: match.outcome == .home)
                statusLine
                team(match.away.name, goals: match.awayGoals, winner: match.outcome == .away)

                Divider()

                VStack(spacing: 3) {
                    Label(DisplayFormat.kickoffTime(match.kickoff, timezone: .current), systemImage: "clock")
                    if let venue = match.venueName {
                        Label(venue, systemImage: "sportscourt")
                            .lineLimit(1)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle(Text(match.status.isLive ? "Live" : " "))
    }

    private func team(_ name: String, goals: Int?, winner: Bool) -> some View {
        HStack {
            Text(name)
                .font(.body.weight(winner ? .semibold : .regular))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer()
            if let goals {
                Text("\(goals)")
                    .font(.title3.monospacedDigit().weight(winner ? .bold : .regular))
            }
        }
    }

    private var statusLine: some View {
        HStack {
            MatchStatusBadge(match: match)
            Spacer()
            Text(match.status.long)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}
