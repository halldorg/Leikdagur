import LeikdagurCore
import SwiftUI
import WidgetKit

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    private let timezone = TimeZone.current

    private var matches: [Match] {
        WidgetFixtures.matches(entry.snapshot, country: entry.country, now: entry.date)
    }

    /// The country actually scoped to (nil when the configured one isn't a favorite), so
    /// the header and empty copy never name a country the list isn't filtered by.
    private var effectiveCountry: String? {
        WidgetFixtures.effectiveCountry(entry.snapshot, country: entry.country)
    }

    /// Nil or from a previous day (the app hasn't refreshed today yet): don't pass off
    /// yesterday's fixtures — or its emptiness — as today's; prompt a refresh instead.
    private var isStale: Bool {
        WidgetFixtures.isStale(entry.snapshot, on: entry.date, timezone: timezone)
    }

    private var hasFavorites: Bool {
        !(entry.snapshot?.favoriteCountries.isEmpty ?? true)
    }

    /// Whether the snapshot is recent enough to show a live match's minute as now.
    /// Past that the badge falls back to the period code in grey — the header
    /// already carries the time the data was loaded.
    private var liveIsCurrent: Bool {
        WidgetFixtures.liveMinuteIsCurrent(entry.snapshot, now: entry.date)
    }

    private var maxRows: Int {
        switch family {
        case .systemSmall: return 3
        case .systemMedium: return 4
        default: return 9
        }
    }

    /// The app and this widget aren't sharing a container at all: nothing has ever been
    /// read, and the App Group didn't resolve here. Distinguished from "nothing to show
    /// today" because no amount of opening the app can fix it — it's a signing/
    /// provisioning gap — and every other empty state would be a lie about the data.
    private var isNotSharing: Bool {
        entry.snapshot == nil && !SharedContainer.isAppGroupAvailable
    }

    /// Two audiences, two messages. A user can only act on "reinstall"; a developer
    /// hitting this in a local build needs to know it's the entitlement, not the data.
    private static var notSharingMessage: String {
        #if DEBUG
        "The App Group didn't resolve. Check the entitlement on both the app and this widget."
        #else
        "Leikdagur can't share data with this widget. Reinstalling the app should fix it."
        #endif
    }

    var body: some View {
        Group {
            if isNotSharing {
                placeholder("Not shared", Self.notSharingMessage)
            } else if isStale {
                placeholder("Open Leikdagur", "Open the app to load today's fixtures.")
            } else if !hasFavorites {
                placeholder("No favorites", "Add favorite countries in Leikdagur.")
            } else if matches.isEmpty {
                placeholder("No matches", effectiveCountry.map { "No fixtures for \($0) today." }
                    ?? "No fixtures for your favorites today.")
            } else {
                content
            }
        }
        // Always open *today* — even when the snapshot is stale (yesterday's), tapping
        // should take you to today's fixtures, not the day the snapshot was captured.
        .widgetURL(URL(string: "leikdagur://day/\(DayKey.string(for: entry.date, timezone: timezone))"))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 5 : 7) {
            header
            ForEach(matches.prefix(maxRows)) { row($0) }
            if matches.count > maxRows {
                Text("+\(matches.count - maxRows) more")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "soccerball").font(.caption)
            Text(effectiveCountry ?? "Today")
                .font(.caption.weight(.semibold)).lineLimit(1)
            Spacer()
            if let snapshot = entry.snapshot {
                Text(snapshot.fetchedAt, style: .time)
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ match: Match) -> some View {
        HStack(spacing: 6) {
            Text(badge(match))
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(badgeColor(match))
                .frame(width: 32, alignment: .leading)
            Text(match.home.name).font(.caption).lineLimit(1)
            Spacer(minLength: 2)
            Text(scoreOrDash(match))
                .font(.caption.monospacedDigit().weight(.semibold))
            Spacer(minLength: 2)
            Text(match.away.name).font(.caption).lineLimit(1)
        }
        .minimumScaleFactor(0.85)
    }

    private func scoreOrDash(_ match: Match) -> String {
        guard match.status.hasStarted, let h = match.homeGoals, let a = match.awayGoals else { return "–" }
        return "\(h)–\(a)"
    }

    private func badge(_ match: Match) -> String {
        switch match.status.phase {
        case .scheduled: return DisplayFormat.kickoffTime(match.kickoff, timezone: timezone)
        case .live:
            guard liveIsCurrent else { return match.status.short }
            return match.status.elapsed.map { "\($0)'" } ?? "LIVE"
        case .halftime: return "HT"
        default: return match.status.short
        }
    }

    private func badgeColor(_ match: Match) -> Color {
        switch match.status.phase {
        case .live, .halftime: return liveIsCurrent ? .green : .secondary
        case .scheduled: return .accentColor
        case .postponed, .suspended: return .orange
        case .cancelled: return .red
        default: return .secondary
        }
    }

    private func placeholder(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "soccerball").font(.title3).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(detail).font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
