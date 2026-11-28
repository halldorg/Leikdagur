import LeikdagurCore
import SwiftUI

/// iOS settings: the API key, request usage/plan, favorites, and the hide-friendlies
/// toggle. (Launch-at-login is macOS-only and intentionally absent here.)
struct SettingsView: View {
    @Environment(APIKeyStore.self) private var apiKeyStore
    @Environment(FixturesViewModel.self) private var model
    @Environment(PreferencesStore.self) private var preferences
    @Environment(QuotaStore.self) private var quota
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var draftKey = ""
    @State private var showError = false

    var body: some View {
        NavigationStack {
            Form {
                keySection
                usageSection
                favoritesSection
                fixturesSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .onAppear {
                draftKey = apiKeyStore.key ?? ""
                if apiKeyStore.hasKey, account.status == nil {
                    Task { await account.refresh() }
                }
            }
        }
    }

    private var keySection: some View {
        Section {
            SecureField("Paste your x-apisports-key", text: $draftKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit(save)
            Button("Save key", action: save)
                .disabled(trimmed.isEmpty || trimmed == (apiKeyStore.key ?? ""))
            if showError {
                Label("That key looks empty.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            Link(destination: URL(string: "https://dashboard.api-football.com/register")!) {
                Label("Get a free key", systemImage: "arrow.up.right.square")
            }
            if apiKeyStore.hasKey {
                Button("Remove key", role: .destructive) {
                    apiKeyStore.clear()
                    account.reset()
                    draftKey = ""
                }
            }
        } header: {
            Text("API-Football Key")
        } footer: {
            Text("Stored in your device Keychain — never written to disk in plain text, never sent anywhere but API-Football.")
        }
    }

    @ViewBuilder
    private var usageSection: some View {
        if apiKeyStore.hasKey {
            Section("Usage & Plan") {
                if let snapshot = quota.latest, let limit = snapshot.dailyLimit {
                    LabeledContent("Today") {
                        HStack(spacing: 6) {
                            if let band = snapshot.budgetBand { BudgetDot(band: band, size: 9) }
                            Text("\(snapshot.dailyUsed ?? 0) / \(limit)").monospacedDigit()
                        }
                    }
                    if let remaining = snapshot.dailyRemaining {
                        LabeledContent("Remaining") {
                            Text("\(remaining)").monospacedDigit()
                                .foregroundStyle(snapshot.budgetBand?.color ?? .secondary)
                        }
                    }
                } else {
                    Text("Usage appears after the first fixtures load.")
                        .foregroundStyle(.secondary)
                }
                if let plan = account.status?.planName {
                    LabeledContent("Plan", value: plan)
                }
                Button("Refresh plan") { Task { await account.refresh() } }
                    .disabled(account.isLoading)
            }
        }
    }

    @ViewBuilder
    private var favoritesSection: some View {
        Section {
            if preferences.hasFavorites {
                ForEach(preferences.sortedFavorites, id: \.self) { name in
                    HStack {
                        Image(systemName: "star.fill").foregroundStyle(.yellow)
                        Text(name)
                    }
                }
                .onDelete { offsets in
                    // Resolve names first: each removal reshuffles `sortedFavorites`.
                    let names = preferences.sortedFavorites
                    for index in offsets where names.indices.contains(index) {
                        preferences.removeFavorite(names[index])
                    }
                }
                Button("Clear all", role: .destructive) { preferences.clearFavorites() }
            } else {
                Text("No favorites yet. Swipe a country in the list to favorite it.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Favorite Countries")
        }
    }

    private var fixturesSection: some View {
        Section {
            Toggle("Hide friendly matches", isOn: Binding(
                get: { preferences.hideFriendlies },
                set: { preferences.hideFriendlies = $0 }
            ))
            Toggle("Show team crests", isOn: Binding(
                get: { preferences.showCrests },
                set: { preferences.showCrests = $0 }
            ))
        } header: {
            Text("Fixtures")
        } footer: {
            Text("Leaves friendlies and club friendlies out of the country list and match counts. Crests are loaded from API-Football's media server when enabled.")
        }
    }

    private var trimmed: String {
        draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        guard apiKeyStore.update(draftKey) else {
            showError = true
            return
        }
        showError = false
        // Publish explicitly: replacing an existing key leaves `hasKey` true, so
        // BrowseView's reload token doesn't change and its publish never fires.
        Task {
            await model.load()
            model.publishWidgetSnapshot()
        }
        // The plan shown belongs to whichever key was saved before.
        account.reset()
        Task { await account.refresh() }
    }
}
