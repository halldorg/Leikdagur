import AppIntents
import LeikdagurCore
import SwiftUI
import WidgetKit

// MARK: - Configuration (App Intents)

/// A country the user can pick for the widget. Backed by the shared snapshot, so
/// configuration is offline and costs no API request.
struct CountryEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Country"
    static let defaultQuery = CountryQuery()

    var id: String   // the country's display name (unique in the feed)
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

struct CountryQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [CountryEntity] {
        identifiers.map { CountryEntity(id: $0) }
    }

    func suggestedEntities() async throws -> [CountryEntity] {
        WidgetFixtures.favoriteCountriesWithFixtures(SharedDayStore().read())
            .map { CountryEntity(id: $0) }
    }
}

struct FixturesWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Today's Fixtures"
    static let description = IntentDescription("Pick one of your favorite countries, or leave it empty to show them all.")

    @Parameter(title: "Country") var country: CountryEntity?
}

// MARK: - Timeline

struct TodayEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot?
    var country: String?
}

/// Cache-first: the provider only ever reads the shared snapshot the app writes (which
/// carries the matches AND the favorites/friendlies to filter by) — it never calls
/// API-Football. WidgetKit's reloads re-render from cache for free.
struct TodayProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: Date(), snapshot: nil, country: nil)
    }

    func snapshot(for configuration: FixturesWidgetIntent, in context: Context) async -> TodayEntry {
        TodayEntry(date: Date(), snapshot: SharedDayStore().read(), country: configuration.country?.id)
    }

    func timeline(for configuration: FixturesWidgetIntent, in context: Context) async -> Timeline<TodayEntry> {
        let now = Date()
        let snapshot = SharedDayStore().read()
        let country = configuration.country?.id
        var entries = [TodayEntry(date: now, snapshot: snapshot, country: country)]
        // A second entry exactly at midnight: the views' staleness rule flips there, so
        // yesterday's fixtures stop passing as today's on time even if WidgetKit honors
        // the reload policy late (it's discretionary). Same as the watch complication.
        if let midnight = Calendar.current.date(
            byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)
        ) {
            entries.append(TodayEntry(date: midnight, snapshot: snapshot, country: country))
        }
        // And one where a live match's minute stops being current, so the views swap
        // it for the load time on schedule rather than at the next reload.
        if let expiry = WidgetFixtures.liveMinuteExpiry(snapshot, now: now) {
            entries.append(TodayEntry(date: expiry, snapshot: snapshot, country: country))
        }
        entries.sort { $0.date < $1.date }
        // Re-render in ~30 min to pick up a fresher snapshot the app / background task
        // may have written. No network here, so this costs nothing against the API.
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60)))
    }
}

// MARK: - Widget

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: "io.halldor.leikdagur.today",
            intent: FixturesWidgetIntent.self,
            provider: TodayProvider()
        ) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Today's Fixtures")
        .description("Today's fixtures for your favorite countries.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
