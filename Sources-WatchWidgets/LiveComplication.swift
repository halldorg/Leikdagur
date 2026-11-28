import LeikdagurCore
import SwiftUI
import WidgetKit

/// Watch-face complication: the single most relevant favorite fixture — live
/// score with the running minute, else the next kickoff. Renders purely from the
/// snapshot the watch app publishes; it never fetches.
struct LiveComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: "io.halldor.leikdagur.watch.complication",
            provider: ComplicationProvider()
        ) { entry in
            ComplicationView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Live Fixtures")
        .description("The live score — or next kickoff — from your favorite countries.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryCorner, .accessoryInline])
    }
}

struct ComplicationEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct ComplicationProvider: TimelineProvider {
    func placeholder(in context: Context) -> ComplicationEntry {
        ComplicationEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (ComplicationEntry) -> Void) {
        completion(ComplicationEntry(date: Date(), snapshot: SharedDayStore().read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ComplicationEntry>) -> Void) {
        let now = Date()
        let snapshot = SharedDayStore().read()
        var entries = [ComplicationEntry(date: now, snapshot: snapshot)]
        // An entry where a live match's minute stops being current, so the view
        // swaps "67′" for the load time on schedule — the watch only refreshes
        // when asked, so this snapshot may be on the face for hours.
        if let expiry = WidgetFixtures.liveMinuteExpiry(snapshot, now: now) {
            entries.append(ComplicationEntry(date: expiry, snapshot: snapshot))
        }
        // A second entry exactly at midnight: the view's staleness rule flips
        // there, so yesterday's board goes calm-empty on time even if WidgetKit
        // honors our reload policy late (it's discretionary).
        if let midnight = Calendar.current.date(
            byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)
        ) {
            entries.append(ComplicationEntry(date: midnight, snapshot: snapshot))
        }
        // The app reloads us after every user-initiated fetch; this policy is only
        // the re-render cadence in between (same-day only — the staleness filter
        // here must match what the view will actually show).
        let matches = WidgetFixtures.isStale(snapshot, on: now, timezone: .current)
            ? []
            : WidgetFixtures.matches(snapshot, now: now)
        let anyLive = matches.contains { $0.status.isLive }
        let nextKickoff = matches
            .filter { $0.status.phase == .scheduled && $0.kickoff > now }
            .map(\.kickoff).min()
        let refresh = anyLive
            ? now.addingTimeInterval(15 * 60)
            : (nextKickoff ?? now.addingTimeInterval(60 * 60))
        entries.sort { $0.date < $1.date }
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }
}

struct ComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ComplicationEntry

    private let timezone = TimeZone.current

    /// Same staleness rule as the phone widgets: never present another day's
    /// snapshot — or its emptiness — as today.
    private var matches: [Match] {
        WidgetFixtures.isStale(entry.snapshot, on: entry.date, timezone: timezone)
            ? []
            : WidgetFixtures.matches(entry.snapshot, now: entry.date)
    }

    private var headline: Match? { WidgetFixtures.headline(matches, now: entry.date) }

    /// Whether the snapshot is recent enough to show a live match's minute as now.
    private var liveIsCurrent: Bool {
        WidgetFixtures.liveMinuteIsCurrent(entry.snapshot, now: entry.date)
    }

    /// "↻ 14:32" — shown in place of the minute once it no longer is.
    private var loadedAt: String {
        WidgetFixtures.loadedAtText(entry.snapshot, timezone: timezone) ?? ""
    }

    var body: some View {
        switch family {
        case .accessoryInline: inline
        case .accessoryCircular: circular
        case .accessoryCorner: corner
        default: rectangular
        }
    }

    // MARK: Rectangular — teams, score, minute

    @ViewBuilder
    private var rectangular: some View {
        if let match = headline {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    MinuteOrTime(match: match, timezone: timezone, liveIsCurrent: liveIsCurrent, loadedAt: loadedAt)
                    Text(match.league.name)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                scoreLine(match.home.name, goals: match.homeGoals)
                scoreLine(match.away.name, goals: match.awayGoals)
            }
            .widgetAccentable()
        } else {
            VStack(spacing: 2) {
                Image(systemName: "soccerball")
                Text("No games")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func scoreLine(_ name: String, goals: Int?) -> some View {
        HStack {
            Text(name).font(.caption).lineLimit(1)
            Spacer(minLength: 2)
            if let goals {
                Text("\(goals)")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .contentTransition(.numericText())
            }
        }
    }

    // MARK: Circular — compact score over minute

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let match = headline {
                VStack(spacing: 0) {
                    Text(compactScore(match))
                        .font(.system(.body, design: .rounded).weight(.semibold))
                        .minimumScaleFactor(0.6)
                    MinuteOrTime(match: match, timezone: timezone, liveIsCurrent: liveIsCurrent, loadedAt: loadedAt)
                        .font(.caption2)
                }
            } else {
                Image(systemName: "soccerball").font(.title3)
            }
        }
        .widgetAccentable()
    }

    // MARK: Corner — score in the label arc

    @ViewBuilder
    private var corner: some View {
        if let match = headline {
            Text(compactScore(match))
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .minimumScaleFactor(0.5)
                .widgetCurvesContent()
                .widgetLabel { Text(cornerLabel(match)) }
        } else {
            Image(systemName: "soccerball")
                .widgetLabel { Text("No games") }
        }
    }

    private func cornerLabel(_ match: Match) -> String {
        let pair = "\(abbrev(match.home.name))–\(abbrev(match.away.name))"
        if match.status.isLive, !liveIsCurrent { return "\(pair) \(loadedAt)" }
        if match.status.isLive, let minute = match.status.elapsed { return "\(pair) \(minute)′" }
        if match.status.phase == .scheduled {
            return "\(pair) \(DisplayFormat.kickoffTime(match.kickoff, timezone: timezone))"
        }
        return "\(pair) \(match.status.short)"
    }

    // MARK: Inline — one line

    @ViewBuilder
    private var inline: some View {
        if let match = headline {
            Text(inlineText(match))
        } else {
            Label("No games today", systemImage: "soccerball")
        }
    }

    private func inlineText(_ match: Match) -> String {
        let pair = "\(abbrev(match.home.name)) \(compactScore(match)) \(abbrev(match.away.name))"
        if match.status.isLive, !liveIsCurrent { return "⚽︎ \(pair) \(loadedAt)" }
        if match.status.isLive, let minute = match.status.elapsed { return "⚽︎ \(pair) \(minute)′" }
        if match.status.phase == .scheduled {
            return "⚽︎ \(abbrev(match.home.name))–\(abbrev(match.away.name)) \(DisplayFormat.kickoffTime(match.kickoff, timezone: timezone))"
        }
        return "⚽︎ \(pair)"
    }

    // MARK: Shared bits

    /// "2–1" once started; the kickoff time before that.
    private func compactScore(_ match: Match) -> String {
        if match.status.hasStarted, let h = match.homeGoals, let a = match.awayGoals {
            return "\(h)–\(a)"
        }
        return DisplayFormat.kickoffTime(match.kickoff, timezone: timezone)
    }

    /// Tiny canvases can't fit full club names — "Manchester United" → "MAN".
    private func abbrev(_ name: String) -> String {
        String(name.prefix(3)).uppercased()
    }
}

/// Green minute while live and current, the load time ("↻ 14:32") once a live
/// match's minute has gone stale, kickoff time when scheduled, code otherwise.
private struct MinuteOrTime: View {
    let match: Match
    let timezone: TimeZone
    let liveIsCurrent: Bool
    let loadedAt: String

    var body: some View {
        if match.status.isLive, !liveIsCurrent {
            Text(loadedAt)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        } else {
            current
        }
    }

    @ViewBuilder
    private var current: some View {
        switch match.status.phase {
        case .live:
            Text(match.status.elapsed.map { "\($0)′" } ?? "LIVE")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.green)
        case .halftime:
            Text("HT").font(.caption2.weight(.semibold)).foregroundStyle(.green)
        case .scheduled:
            Text(DisplayFormat.kickoffTime(match.kickoff, timezone: timezone))
                .font(.caption2.weight(.semibold))
        default:
            Text(match.status.short)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}
