import LeikdagurCore
import SwiftUI

struct MatchRowView: View {
    let match: Match
    let timezone: TimeZone

    var body: some View {
        HStack(spacing: 12) {
            statusBadge
                .frame(width: 56, alignment: .leading)

            teamLabel(match.home, isWinner: match.outcome == .home, alignment: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)

            scoreView
                .frame(minWidth: 52)

            teamLabel(match.away, isWinner: match.outcome == .away, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
        .help(match.status.long)
    }

    // MARK: Pieces

    private func teamLabel(_ team: Team, isWinner: Bool, alignment: HorizontalAlignment) -> some View {
        HStack(spacing: 7) {
            if alignment == .trailing {
                Text(team.name)
                    .multilineTextAlignment(.trailing)
                CrestImage(url: team.logoURL, size: 22)
            } else {
                CrestImage(url: team.logoURL, size: 22)
                Text(team.name)
                    .multilineTextAlignment(.leading)
            }
        }
        .font(.body.weight(isWinner ? .semibold : .regular))
        .lineLimit(2)
    }

    private var scoreView: some View {
        Group {
            if let score = match.scoreText {
                Text(score)
                    .font(.title3.weight(.semibold).monospacedDigit())
            } else {
                Text("vs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusBadge: some View {
        Text(badgeText)
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(badgeColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(badgeColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))
    }

    private var badgeText: String {
        switch match.status.phase {
        case .scheduled:
            return DisplayFormat.kickoffTime(match.kickoff, timezone: timezone)
        case .live:
            if let elapsed = match.status.elapsed { return "\(elapsed)'" }
            return "LIVE"
        case .halftime:
            return "HT"
        case .finished:
            return match.status.short        // FT / AET / PEN
        case .postponed:
            return "PST"
        case .suspended:
            return "SUSP"
        case .cancelled:
            return match.status.short        // CANC / ABD / WO
        case .unknown:
            return match.status.short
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

/// A team/league crest loaded from a remote PNG, with a neutral placeholder.
/// Renders nothing unless the user has opted in (Settings › Show team crests):
/// crests come from the provider's CDN and club artwork is trademarked, so the
/// default experience stays crest-free.
struct CrestImage: View {
    @Environment(PreferencesStore.self) private var preferences
    let url: URL?
    var size: CGFloat = 22

    var body: some View {
        if preferences.showCrests { crest }
    }

    private var crest: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFit()
            case .failure:
                placeholder
            case .empty:
                placeholder.redacted(reason: .placeholder)
            @unknown default:
                placeholder
            }
        }
        .frame(width: size, height: size)
    }

    private var placeholder: some View {
        Image(systemName: "shield")
            .resizable()
            .scaledToFit()
            .foregroundStyle(.tertiary)
            .padding(2)
    }
}
