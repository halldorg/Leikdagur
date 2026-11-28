import AppIntents
import LeikdagurCore
import SwiftUI
import WidgetKit

/// Lock Screen / StandBy accessory widget. Reuses the same configuration intent and
/// cache-first provider as the Home Screen widget — it never fetches.
struct LockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: "io.halldor.leikdagur.lockscreen",
            intent: FixturesWidgetIntent.self,
            provider: TodayProvider()
        ) { entry in
            LockScreenWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Fixtures")
        .description("Today's next or live match on your Lock Screen.")
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
