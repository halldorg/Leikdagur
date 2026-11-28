import LeikdagurCore
import SwiftUI

/// First-run key entry: says what the key is for and where it is stored.
struct OnboardingView: View {
    @Environment(APIKeyStore.self) private var apiKeyStore
    @Environment(FixturesViewModel.self) private var model
    @Environment(\.openURL) private var openURL

    @State private var draftKey = ""
    @State private var showError = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "soccerball")
                        .font(.system(size: 56))
                        .foregroundStyle(.tint)
                        .padding(.top, 32)

                    VStack(spacing: 8) {
                        Text("Welcome to Leikdagur")
                            .font(.title.weight(.semibold))
                        Text("Football fixtures by country and date, powered by your own free API-Football key. The key is stored in your device Keychain.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal)

                    VStack(alignment: .leading, spacing: 8) {
                        SecureField("Paste your x-apisports-key", text: $draftKey)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onSubmit(save)

                        if showError {
                            Label("That key looks empty. Paste a valid key.", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }

                        Button("Save key", action: save)
                            .buttonStyle(.borderedProminent)
                            .frame(maxWidth: .infinity)
                            .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.horizontal)

                    Button {
                        if let url = URL(string: "https://dashboard.api-football.com/register") {
                            openURL(url)
                        }
                    } label: {
                        Label("Get a free key at dashboard.api-football.com", systemImage: "arrow.up.right.square")
                            .font(.callout)
                    }
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("Set up")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func save() {
        guard apiKeyStore.update(draftKey) else {
            showError = true
            return
        }
        showError = false
        // The first key flips `hasKey`, so BrowseView's reload token changes and it
        // publishes too. Doing it here as well costs nothing and doesn't rely on that.
        Task {
            await model.load()
            model.publishWidgetSnapshot()
        }
    }
}
