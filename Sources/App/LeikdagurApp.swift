import LeikdagurCore
import SwiftUI

@main
struct LeikdagurApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @State private var apiKeyStore = APIKeyStore()
    @State private var preferences: PreferencesStore
    /// Latest rate-limit snapshot, fed from every response's headers.
    @State private var quotaStore: QuotaStore
    /// Account/plan behind the current key, loaded on demand.
    @State private var accountStore: AccountStore
    /// Drives the on-demand browser window (free date/country navigation).
    @State private var browserModel: FixturesViewModel
    /// Drives the menu-bar panel — pinned to today and the default country.
    @State private var menuModel: FixturesViewModel

    init() {
        // The service reads the key from the Keychain on every request, so it
        // never holds a stale copy and works off the main actor. It also reports
        // the rate-limit headers it sees, so usage is tracked at no extra cost.
        let quotaStore = QuotaStore()
        let service = APIFootballService(
            apiKeyProvider: APIKeyStore.keychainReader(),
            quotaReporter: { snapshot in
                Task { @MainActor in quotaStore.update(snapshot) }
            }
        )
        let preferences = PreferencesStore()
        _preferences = State(initialValue: preferences)
        _quotaStore = State(initialValue: quotaStore)
        _accountStore = State(initialValue: AccountStore(service: service))
        // One cache for both surfaces: opening the browser window after the panel
        // has loaded today (or the reverse) reads what is already held instead of
        // requesting the same fixtures and country directory a second time.
        let cache = FixturesCache()
        _browserModel = State(initialValue: FixturesViewModel(
            service: service,
            favoriteCountryNames: preferences.favoriteCountryNames,
            hideFriendlies: preferences.hideFriendlies,
            cache: cache
        ))
        _menuModel = State(initialValue: FixturesViewModel(
            service: service,
            favoriteCountryNames: preferences.favoriteCountryNames,
            hideFriendlies: preferences.hideFriendlies,
            cache: cache
        ))
    }

    var body: some Scene {
        // Default mode: the menu-bar item and its panel.
        MenuBarExtra {
            MenuBarContentView()
                .environment(apiKeyStore)
                .environment(preferences)
                .environment(menuModel)
                .environment(quotaStore)
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)

        // On-demand browser window. The app launches as a menu-bar agent
        // (.accessory), which keeps this window from showing until openWindow(id:)
        // is called from the panel.
        Window("Leikdagur", id: WindowID.browser) {
            ContentView()
                .environment(apiKeyStore)
                .environment(preferences)
                .environment(browserModel)
                .environment(quotaStore)
                .environment(accountStore)
                .frame(minWidth: 820, minHeight: 560)
                // When the browser window closes, drop back to a menu-bar agent.
                .onDisappear { AppDelegate.resignToAccessory() }
        }
        .defaultSize(width: 1040, height: 720)
        .commands {
            SidebarCommands()
        }
    }
}

/// The menu-bar status item. On first launch with no key it opens the onboarding
/// window once — but only then; with a key set it does nothing, so the app stays
/// menu-bar-only. Running this from the label's task (rather than at
/// `applicationWillFinishLaunching`) avoids the flaky early Keychain read.
private struct MenuBarLabel: View {
    @Environment(\.openWindow) private var openWindow
    @State private var didCheck = false

    var body: some View {
        Image(systemName: "soccerball")
            .task {
                guard !didCheck else { return }
                didCheck = true
                // Re-read the Keychain here (post-launch) rather than trusting the
                // value captured at App init — the early read can flake on freshly
                // signed builds and would otherwise open a window with a key set.
                let hasKey = !(KeychainStore.read() ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if !hasKey {
                    AppDelegate.activateRegular()
                    openWindow(id: WindowID.browser)
                }
            }
    }
}
