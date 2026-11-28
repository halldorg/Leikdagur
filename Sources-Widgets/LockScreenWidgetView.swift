import LeikdagurCore
import SwiftUI
import WidgetKit

struct LockScreenWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    private let timezone = TimeZone.current
    /// Stale (or nil) snapshot → render empty rather than presenting a previous day's
    /// fixtures as today's, mirroring the Home Screen widget.
    private var isStale: Bool { WidgetFixtures.isStale(entry.snapshot, on: entry.date, timezone: timezone) }
    private var matches: [Match] {
        isStale ? [] : WidgetFixtures.matches(entry.snapshot, country: entry.country, now: entry.date)
    }
    private var headline: Match? { WidgetFixtures.headline(matches, now: entry.date) }
    /// Whether the snapshot is recent enough to show a live match's minute as now.
    private var liveIsCurrent: Bool { WidgetFixtures.liveMinuteIsCurrent(entry.snapshot, now: entry.date) }
    /// "↻ 14:32" — shown in place of the minute once it no longer is.
    private var loadedAt: String { WidgetFixtures.loadedAtText(entry.snapshot, timezone: timezone) ?? "" }

    var body: some View {
        switch family {
        case .accessoryInline: inline
        case .accessoryCircular: circular
        default: rectangular
        }
    }

    // MARK: Inline — one line

    @ViewBuilder
    private var inline: some View {
        if let match = headline {
            Label(inlineText(match), systemImage: "soccerball")
        } else {
            Label("No fixtures today", systemImage: "soccerball")
        }
    }

    private func inlineText(_ match: Match) -> String {
        if match.status.isLive, let h = match.homeGoals, let a = match.awayGoals {
            let minute = liveIsCurrent ? (match.status.elapsed.map { " \($0)'" } ?? "") : " \(loadedAt)"
            return "\(match.home.name) \(h)–\(a) \(match.away.name)\(minute)"
        }
        return "\(match.home.name)–\(match.away.name) \(DisplayFormat.kickoffTime(match.kickoff, timezone: timezone))"
    }

    // MARK: Circular — a count

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: "soccerball").font(.caption2)
                Text("\(matches.count)")
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .contentTransition(.numericText())
            }
        }
        .widgetAccentable()
    }

    // MARK: Rectangular — a mini list

    @ViewBuilder
    private var rectangular: some View {
        if matches.isEmpty {
            Label("No fixtures today", systemImage: "soccerball").font(.caption)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(matches.prefix(3)) { match in
                    HStack(spacing: 4) {
                        Text(badge(match))
                            .font(.caption2.weight(.semibold).monospacedDigit())
                        Text("\(match.home.name) – \(match.away.name)")
                            .font(.caption2)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    private func badge(_ match: Match) -> String {
        switch match.status.phase {
        case .scheduled: return DisplayFormat.kickoffTime(match.kickoff, timezone: timezone)
        case .live:
            if let h = match.homeGoals, let a = match.awayGoals { return "\(h)–\(a)" }
            guard liveIsCurrent else { return match.status.short }
            return match.status.elapsed.map { "\($0)'" } ?? "LIVE"
        case .halftime: return "HT"
        case .finished:
            if let h = match.homeGoals, let a = match.awayGoals { return "\(h)–\(a)" }
            return match.status.short
        default: return match.status.short
        }
    }
}
