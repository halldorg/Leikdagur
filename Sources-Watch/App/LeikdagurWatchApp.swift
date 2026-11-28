import LeikdagurCore
import SwiftUI
import WidgetKit

/// No polling loop and no background fetch. The API is hit when the user taps
/// refresh or shakes the wrist, and when the app comes to the front *if* that can
/// show something new (see `LiveBoardViewModel.shouldLoadOnActivation`).
@main
struct LeikdagurWatchApp: App {
    @State private var apiKeyStore = APIKeyStore()
    /// Single shared board so manual refreshes and sync updates share one cache.
    @State private var board: LiveBoardViewModel

    init() {
        // Keep the last-known daily budget (from the response headers) so a wrist
        // raise can tell when the day's requests are nearly gone.
        let service = APIFootballService(
            apiKeyProvider: APIKeyStore.keychainReader(),
            quotaReporter: { SharedQuota.persist($0) }
        )
        _board = State(initialValue: LiveBoardViewModel(
            service: service,
            favoriteCountryNames: WatchSyncClient.storedFavorites(),
            hideFriendlies: WatchSyncClient.storedHideFriendlies()
        ))
    }

    var body: some Scene {
        WindowGroup {
            LiveBoardView()
                .environment(apiKeyStore)
                .environment(board)
                .task {
                    WatchSyncClient.shared.activate { payload in
                        // Persisted by the client already; refresh the live UI. No
                        // fetch here — favorites re-filter the cached matches
                        // locally, and the key arriving enables the user's next
                        // request; only first-run (nothing loaded, key just
                        // arrived, user is looking at the app) loads immediately.
                        apiKeyStore.refreshFromKeychain()
                        board.favoriteCountryNames = payload.favoriteCountryNames
                        board.hideFriendlies = payload.hideFriendlies
                        if board.state == .idle, apiKeyStore.hasKey {
                            Task {
                                await board.load()
                                board.publishComplications()
                            }
                        }
                    }
                }
        }
    }
}

extension LiveBoardViewModel {
    /// Hand the latest board to the complications: write the shared snapshot and
    /// ask WidgetKit to re-render. No-op until a load has succeeded.
    @MainActor
    func publishComplications() {
        guard let snapshot = snapshotForComplications() else { return }
        SharedDayStore().write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
