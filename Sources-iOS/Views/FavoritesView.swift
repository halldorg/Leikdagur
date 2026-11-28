import LeikdagurCore
import SwiftUI

/// The main screen: the selected day's fixtures across every favorite country,
/// grouped by country — the same glance the macOS menu-bar panel gives. A day pager
/// is pinned to the top; tapping a match opens its detail; the search button opens
/// the full country browser to add favorites or look one up.
struct FavoritesView: View {
    @Environment(FixturesViewModel.self) private var model
    @Environment(PreferencesStore.self) private var preferences
    @Binding var showingSettings: Bool
    @State private var selectedMatch: Match?

    private var sections: [CountryMatches] { model.favoriteCountrySections }

    var body: some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) { DayPager() }
            .refreshable { await model.refreshAndPublish() }
            .sheet(item: $selectedMatch) { MatchDetailSheet(match: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: BrowseRoute.countries) {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Browse countries")
                }
                if model.isRevalidating {
                    ToolbarItem(placement: .topBarTrailing) {
                        ProgressView().controlSize(.small)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        // Favorites gate first, like the macOS panel: a brand-new user with no
        // favorites always gets the "Browse countries" onboarding — never a spinner or
        // an error wall — since adding favorites is the whole point of this screen.
        if !preferences.hasFavorites {
            noFavoritesState
        } else if case .failed(let text) = model.state {
            ContentUnavailableView("Couldn’t load", systemImage: "wifi.exclamationmark",
                                   description: Text(text))
        } else if model.state == .loading && (model.allMatches.isEmpty || !model.isContentForSelectedDay) {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if sections.isEmpty {
            noMatchesState
        } else {
            List {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.matches) { match in
                            Button { selectedMatch = match } label: {
                                MatchRow(match: match, timezone: model.timezone)
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        countryHeader(section.country, count: section.matches.count)
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    /// 1 favorite → its name; many → "Favorites"; none → the app name. Matches the
    /// macOS panel's header.
    private var title: String {
        let favorites = preferences.sortedFavorites
        if favorites.count == 1 { return favorites[0] }
        if favorites.isEmpty { return "Leikdagur" }
        return "Favorites"
    }

    private func countryHeader(_ country: Country, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(country.flagEmoji)
            Text(country.name).font(.subheadline.weight(.semibold))
            Spacer()
            Text("\(count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .textCase(nil)
    }

    private var noFavoritesState: some View {
        ContentUnavailableView {
            Label("No favorite countries", systemImage: "star")
        } description: {
            Text("Add countries and their fixtures all show up here, in one place.")
        } actions: {
            NavigationLink(value: BrowseRoute.countries) {
                Text("Browse countries")
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var noMatchesState: some View {
        ContentUnavailableView {
            Label("No matches", systemImage: "calendar")
        } description: {
            Text(emptyDetail)
        }
    }

    private var emptyDetail: String {
        switch model.dayOffsetFromToday {
        case 0: return "None of your favorite countries have fixtures today."
        case ..<0: return "None of your favorite countries played on this day."
        default: return "No fixtures scheduled for your favorite countries yet."
        }
    }
}
