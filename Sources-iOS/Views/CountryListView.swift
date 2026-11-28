import LeikdagurCore
import SwiftUI

/// The country browser, pushed from the favorites screen: searchable, with swipe
/// actions to favorite. Each row pushes that country's fixtures. Favoriting here is
/// what populates the main favorites overview.
struct CountryListView: View {
    @Environment(FixturesViewModel.self) private var model
    @Environment(PreferencesStore.self) private var preferences

    var body: some View {
        @Bindable var model = model
        List {
            ForEach(model.filteredCountries) { country in
                NavigationLink(value: BrowseRoute.country(country)) {
                    rowLabel(country)
                }
                .swipeActions(edge: .leading) {
                    Button {
                        preferences.toggleFavorite(country.name)
                    } label: {
                        Label(preferences.isFavorite(country.name) ? "Unfavorite" : "Favorite",
                              systemImage: preferences.isFavorite(country.name) ? "star.slash" : "star")
                    }
                    .tint(.yellow)
                }
            }
        }
        .searchable(text: $model.searchText, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Filter countries")
        .navigationTitle("Countries")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func rowLabel(_ country: Country) -> some View {
        HStack(spacing: 10) {
            Text(country.flagEmoji)
            Text(country.name).lineLimit(1)
            if preferences.isFavorite(country.name) {
                Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
            }
            Spacer()
            Text("\(model.matchCount(for: country))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}
