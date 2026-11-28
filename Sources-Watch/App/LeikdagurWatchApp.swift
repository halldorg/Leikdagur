import LeikdagurCore
import SwiftUI
import WidgetKit

/// The API is only ever hit at the user's request — opening the app, tapping
/// refresh, or shaking the wrist. No polling loop, no background fetch: the
/// watch spends zero quota on its own.
@main
struct LeikdagurWatchApp: App {
    @State private var apiKeyStore = APIKeyStore()
    /// Single shared board so manual refreshes and sync updates share one cache.
    @State private var board: LiveBoardViewModel

    init() {
        let service = APIFootballService(apiKeyProvider: APIKeyStore.keychainReader())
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
