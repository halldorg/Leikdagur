import LeikdagurCore
import SwiftUI

@main
struct LeikdagurMobileApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var apiKeyStore = APIKeyStore()
    @State private var preferences: PreferencesStore
    /// Latest rate-limit snapshot, fed from every response's headers.
    @State private var quotaStore: QuotaStore
    /// Account/plan behind the current key, loaded on demand.
    @State private var accountStore: AccountStore
    /// Single shared view model so the per-day cache protects the request budget.
    @State private var model: FixturesViewModel

    init() {
        let quotaStore = QuotaStore()
        let service = APIFootballService(
            apiKeyProvider: APIKeyStore.keychainReader(),
            quotaReporter: { snapshot in
                // Mirror the band into shared storage so the background task can
                // honour a red/amber budget even from a cold process launch.
                SharedQuota.persist(snapshot)
                Task { @MainActor in quotaStore.update(snapshot) }
            }
        )
        let preferences = PreferencesStore()
        _preferences = State(initialValue: preferences)
        _quotaStore = State(initialValue: quotaStore)
        _accountStore = State(initialValue: AccountStore(service: service))
        _model = State(initialValue: FixturesViewModel(
            service: service,
            favoriteCountryNames: preferences.favoriteCountryNames,
            hideFriendlies: preferences.hideFriendlies
        ))
        // Activate here, not in a view task: when the watch's key request
        // background-launches this app, no scene ever appears — init is the only
        // code guaranteed to run, and without a delegate the request can't land.
        PhoneWatchSync.shared.activate()
    }

    /// The complete state the watch needs to operate on its own.
    private var watchPayload: WatchSyncPayload {
        WatchSyncPayload(apiKey: apiKeyStore.key,
                         favoriteCountryNames: preferences.favoriteCountryNames,
                         hideFriendlies: preferences.hideFriendlies)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(apiKeyStore)
                .environment(preferences)
                .environment(quotaStore)
                .environment(accountStore)
                .environment(model)
                // Arm the background refresh on the first foreground session — the app
                // launches into .active and may never be backgrounded for a while, so
                // the .onChange below alone could leave the task unscheduled at first.
                .task { BackgroundRefresh.schedule() }
                .onChange(of: scenePhase) { _, phase in
                    // Re-arm the background refresh each time we leave the foreground.
                    if phase == .background { BackgroundRefresh.schedule() }
                }
                // Keep the paired watch supplied with the API key + favorites scope.
                // Pushing the full payload on every relevant change is cheap: the
                // system skips identical application contexts.
                .task { PhoneWatchSync.shared.push(watchPayload) }
                .onChange(of: apiKeyStore.key) { PhoneWatchSync.shared.push(watchPayload) }
                .onChange(of: preferences.favoriteCountryNames) { PhoneWatchSync.shared.push(watchPayload) }
                .onChange(of: preferences.hideFriendlies) { PhoneWatchSync.shared.push(watchPayload) }
        }
        // Registers the BGAppRefreshTask handler. The system runs it opportunistically;
        // the shared FetchGate inside caps the actual API spend. We re-schedule after
        // each run so the cycle continues.
        .backgroundTask(.appRefresh(BackgroundRefresh.taskID)) {
            await BackgroundRefresh.handle()
            BackgroundRefresh.schedule()
        }
    }
}
