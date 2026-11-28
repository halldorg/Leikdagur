import LeikdagurCore
import SwiftUI

/// The app's preferences, laid out as a native macOS tabbed settings sheet: each
/// concern (key, usage, favorites, general) gets its own grouped `Form` page, so
/// nothing competes for space and the action bar always stays in view.
struct SettingsView: View {
    @Environment(APIKeyStore.self) private var apiKeyStore
    @Environment(FixturesViewModel.self) private var viewModel
    @Environment(PreferencesStore.self) private var preferences
    @Environment(QuotaStore.self) private var quota
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var draftKey: String = ""
    @State private var didSaveError = false
    @State private var didSaveOK = false
    @State private var selection: Tab = .key

    private enum Tab: Hashable { case key, usage, favorites, general }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selection) {
                keyTab
                    .tabItem { Label("Key", systemImage: "key.fill") }
                    .tag(Tab.key)
                usageTab
                    .tabItem { Label("Usage", systemImage: "chart.bar.fill") }
                    .tag(Tab.usage)
                favoritesTab
                    .tabItem { Label("Favorites", systemImage: "star.fill") }
                    .tag(Tab.favorites)
                generalTab
                    .tabItem { Label("General", systemImage: "gearshape.fill") }
                    .tag(Tab.general)
            }
            .scenePadding([.top, .horizontal])

            Divider()
            HStack {
                if !apiKeyStore.hasKey {
                    Label("No key yet — fixtures won't load.", systemImage: "exclamationmark.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .padding(12)
        }
        .frame(width: 520, height: 500)
        .background {
            // Esc closes the sheet regardless of which field has focus.
            Button("") { dismiss() }
                .keyboardShortcut(.cancelAction)
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onAppear {
            draftKey = apiKeyStore.key ?? ""
            preferences.refreshLaunchAtLogin()
            if apiKeyStore.hasKey, account.status == nil {
                Task { await account.refresh() }
            }
        }
    }

    // MARK: - Key

    private var keyTab: some View {
        Form {
            Section {
                HStack(spacing: 8) {
                    SecureField("Paste your x-apisports-key", text: $draftKey)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(saveKey)
                        .onChange(of: draftKey) { didSaveOK = false; didSaveError = false }
                    Button("Save", action: saveKey)
                        .disabled(trimmedKey.isEmpty || trimmedKey == (apiKeyStore.key ?? ""))
                }

                if didSaveError {
                    Label("That key looks empty. Paste a valid key.", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                } else if didSaveOK {
                    Label("Saved.", systemImage: "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(.green)
                }
            } header: {
                Text("API-Football Key")
            } footer: {
                Text("Stored securely in your macOS Keychain — never written to disk in plain text.")
            }

            Section {
                if apiKeyStore.hasKey {
                    Label("A key is currently saved.", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                }
                Link(destination: URL(string: "https://dashboard.api-football.com/register")!) {
                    Label("Get a free key at dashboard.api-football.com", systemImage: "arrow.up.right.square")
                }
                if apiKeyStore.hasKey {
                    Button("Remove key", role: .destructive) {
                        apiKeyStore.clear()
                        account.reset()
                        draftKey = ""
                        didSaveOK = false
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Usage

    @ViewBuilder
    private var usageTab: some View {
        Form {
            if !apiKeyStore.hasKey {
                Section {
                    Text("Add a key on the **Key** tab to see your plan and request usage.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section("Today") {
                    if let snapshot = quota.latest, let limit = snapshot.dailyLimit {
                        LabeledContent("Requests used") {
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
                        if let perMin = snapshot.minuteRemaining, let perMinute = snapshot.minuteLimit {
                            LabeledContent("Per minute", value: "\(perMin) / \(perMinute)")
                        }
                    } else {
                        Text("Usage appears after the first fixtures load.")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Plan") {
                    if account.isLoading {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Checking your plan…").foregroundStyle(.secondary)
                        }
                    } else if let status = account.status {
                        if let plan = status.planName {
                            LabeledContent("Plan", value: plan)
                        }
                        if let email = status.accountEmail, !email.isEmpty {
                            LabeledContent("Account", value: email)
                        }
                        if status.planName == nil && (status.accountEmail ?? "").isEmpty {
                            Text("Plan details unavailable.").foregroundStyle(.secondary)
                        }
                    } else if let error = account.lastError {
                        Text(error).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack {
                        Button("Refresh") { Task { await account.refresh() } }
                            .controlSize(.small)
                            .disabled(account.isLoading)
                        Spacer()
                        Link(destination: URL(string: "https://www.api-football.com/pricing")!) {
                            Label("See all plans", systemImage: "arrow.up.right.square")
                        }
                        .font(.callout)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Favorites

    @ViewBuilder
    private var favoritesTab: some View {
        Form {
            Section {
                if preferences.hasFavorites {
                    ForEach(preferences.sortedFavorites, id: \.self) { name in
                        LabeledContent {
                            Button("Remove") { preferences.removeFavorite(name) }
                                .controlSize(.small)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "star.fill").foregroundStyle(.yellow)
                                Text(name)
                            }
                        }
                    }
                } else {
                    Text("No favorites yet. Right-click a country in the sidebar → “Add to Favorites.”")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Favorite Countries")
            } footer: {
                Text("Their fixtures fill the menu-bar panel, and they're pinned to the top of the sidebar.")
            }

            if preferences.hasFavorites {
                Section {
                    Button("Clear all", role: .destructive) { preferences.clearFavorites() }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - General

    private var generalTab: some View {
        Form {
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
                Text("Leaves friendlies and club friendlies out of the sidebar, the menu-bar panel, and match counts. Crests are loaded from API-Football's media server when enabled.")
            }

            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { preferences.launchAtLogin },
                    set: { preferences.launchAtLogin = $0 }
                ))
            } header: {
                Text("Startup")
            } footer: {
                Text("Starts Leikdagur in the menu bar when you log in. No window opens — it stays out of the way until you need it.")
            }

            Section("About") {
                LabeledContent("Leikdagur", value: appVersion)
                Link(destination: URL(string: "https://www.api-football.com")!) {
                    Label("Powered by API-Football", systemImage: "arrow.up.right.square")
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Helpers

    private var trimmedKey: String {
        draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(version) (\(build))"
    }

    private func saveKey() {
        guard apiKeyStore.update(draftKey) else {
            didSaveError = true
            didSaveOK = false
            return
        }
        didSaveError = false
        didSaveOK = true
        // A key just landed — reload fixtures and re-check the plan (the one on
        // screen belongs to whichever key was saved before).
        Task { await viewModel.load() }
        account.reset()
        Task { await account.refresh() }
    }
}
