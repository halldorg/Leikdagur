import LeikdagurCore
import SwiftUI

struct ContentView: View {
    @Environment(FixturesViewModel.self) private var viewModel
    @Environment(APIKeyStore.self) private var apiKeyStore
    @Environment(PreferencesStore.self) private var preferences
    @State private var showingSettings = false

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationSplitView {
            CountrySidebarView()
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 360)
        } detail: {
            detail
                .navigationTitle("Leikdagur")
                .toolbar { toolbar }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        // Reload whenever the selected day changes, the wall-clock day rolls over
        // (so a window left open past midnight refetches on its next render rather
        // than showing yesterday's live scores), or a key is added/removed.
        .task(id: ReloadToken(
            day: DayKey.string(for: viewModel.selectedDate, timezone: viewModel.timezone),
            today: DayKey.string(for: Date(), timezone: viewModel.timezone),
            hasKey: apiKeyStore.hasKey
        )) {
            guard apiKeyStore.hasKey else { return }
            await viewModel.load()
        }
        // Re-select (no refetch) when favorites change.
        .onChange(of: preferences.favoriteCountryNames) { _, newValue in
            viewModel.favoriteCountryNames = newValue
            viewModel.applyFavorites()
        }
        // Re-filter (no refetch) when the hide-friendlies preference changes.
        .onChange(of: preferences.hideFriendlies) { _, newValue in
            viewModel.hideFriendlies = newValue
            viewModel.applyFilters()
        }
    }

    @ViewBuilder
    private var detail: some View {
        if !apiKeyStore.hasKey {
            OnboardingView { showingSettings = true }
        } else {
            switch viewModel.state {
            case .idle, .loading:
                LoadingView()
            case .failed(let message):
                ErrorView(message: message) {
                    Task { await viewModel.load() }
                }
            case .loaded:
                if viewModel.selectedCountry == nil {
                    EmptyDayView(timezone: viewModel.timezone, date: viewModel.selectedDate)
                } else {
                    MatchListView()
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                Task { await viewModel.load(forceRefresh: true) }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            // Also while a load is on the wire: a second press would cancel that
            // request (already billed) and issue it again.
            .disabled(!apiKeyStore.hasKey || viewModel.state == .loading || viewModel.isRevalidating)
            .help("Reload fixtures for the selected day")
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                showingSettings = true
            } label: {
                Label("Settings", systemImage: "key")
            }
            .help("Manage your API-Football key")
        }
    }
}

/// Combines the inputs that should trigger a reload into one `Hashable` id.
private struct ReloadToken: Hashable {
    let day: String
    let today: String
    let hasKey: Bool
}
