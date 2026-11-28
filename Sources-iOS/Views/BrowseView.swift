import LeikdagurCore
import SwiftUI

/// The top-level browse container. Lands on the favorites overview (the same
/// country-grouped view as the macOS menu-bar panel) and owns the reload trigger,
/// the settings sheet, deep-link routing, and the widget-snapshot publish — so they
/// stay alive whichever screen is pushed on top.
struct BrowseView: View {
    @Environment(FixturesViewModel.self) private var model
    @Environment(APIKeyStore.self) private var apiKeyStore
    @Environment(PreferencesStore.self) private var preferences
    @Environment(QuotaStore.self) private var quota
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingSettings = false
    /// Set when the app goes to the background, so only a genuine return to the
    /// foreground (not a Control Center peek) revalidates.
    @State private var wasBackgrounded = false
    /// Whether today was on screen when the app went to the background.
    @State private var leftOnToday = true
    @State private var path: [BrowseRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            FavoritesView(showingSettings: $showingSettings)
                .navigationDestination(for: BrowseRoute.self) { route in
                    switch route {
                    case .countries:
                        CountryListView()
                    case .country(let country):
                        CountryFixturesView(country: country)
                    }
                }
        }
        // Reload when the selected day changes, the wall-clock day rolls over, or a
        // key is added/removed. Revisited days are served from cache (no fetch).
        .task(id: ReloadToken(
            day: DayKey.string(for: model.selectedDate, timezone: model.timezone),
            today: DayKey.string(for: Date(), timezone: model.timezone),
            hasKey: apiKeyStore.hasKey
        )) {
            guard apiKeyStore.hasKey else { return }
            await model.load()
            model.publishWidgetSnapshot()
        }
        // Coming back from the background re-fires nothing above (same day, same key),
        // so scores would sit frozen at whatever they were when the app was left.
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                wasBackgrounded = true
                leftOnToday = model.isShowingToday
            case .active:
                guard wasBackgrounded else { return }
                wasBackgrounded = false
                Task { await revalidateOnForeground() }
            default:
                break
            }
        }
        .onChange(of: preferences.favoriteCountryNames) { _, newValue in
            model.favoriteCountryNames = newValue
            model.applyFavorites()
            // Republish the snapshot so the widget re-scopes to the new favorites now.
            model.publishWidgetSnapshot()
        }
        .onChange(of: preferences.hideFriendlies) { _, newValue in
            model.hideFriendlies = newValue
            model.applyFilters()
            model.publishWidgetSnapshot()
        }
        .sheet(isPresented: $showingSettings) { SettingsView() }
        .onOpenURL { handleDeepLink($0) }
    }

    /// Cache-aware: only a stale *today* reaches the network (other days are served
    /// from cache), and not at all on a red budget — pull-to-refresh still works then.
    /// Left on today and back on a later day → follow the day instead of reopening
    /// on "Yesterday".
    private func revalidateOnForeground() async {
        guard apiKeyStore.hasKey, quota.band != .red else { return }
        if leftOnToday, !model.isShowingToday {
            await model.goToToday()
        } else {
            await model.load()
        }
        model.publishWidgetSnapshot()
    }

    /// `leikdagur://day/{yyyy-MM-dd}` sets the day; `leikdagur://country/{name}` pushes
    /// that country's fixtures. Routing lives here because this view owns the nav path.
    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "leikdagur" else { return }
        switch url.host {
        case "day":
            let raw = url.pathComponents.last ?? ""
            if let date = DeepLink.date(fromKey: raw, timezone: model.timezone) {
                model.selectedDate = date
                // No publish: this loads some other day, and the snapshot carries
                // today's fixtures — which this load doesn't touch.
                Task { await model.load() }
            }
        case "country":
            let name = (url.pathComponents.last ?? "").removingPercentEncoding ?? ""
            if let country = model.availableCountries.first(where: { $0.name == name }) {
                path = [.country(country)]
            }
        default:
            break
        }
    }
}

/// Destinations pushed on top of the favorites overview.
enum BrowseRoute: Hashable {
    /// The full, searchable country browser (for adding favorites or one-off lookups).
    case countries
    /// One country's fixtures for the selected day.
    case country(Country)
}

/// Combines the inputs that should trigger a reload into one `Hashable` id.
private struct ReloadToken: Hashable {
    let day: String
    let today: String
    let hasKey: Bool
}
