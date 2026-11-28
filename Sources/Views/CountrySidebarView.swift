import LeikdagurCore
import SwiftUI

struct CountrySidebarView: View {
    @Environment(FixturesViewModel.self) private var viewModel
    @Environment(PreferencesStore.self) private var preferences

    var body: some View {
        @Bindable var viewModel = viewModel

        VStack(spacing: 0) {
            DatePicker(
                "Date",
                selection: $viewModel.selectedDate,
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            .padding(.horizontal, 8)
            .padding(.top, 8)

            Divider()

            List(selection: $viewModel.selectedCountry) {
                Section("Countries") {
                    if viewModel.availableCountries.isEmpty {
                        Text("No countries for this day")
                            .foregroundStyle(.secondary)
                            .font(.callout)
                    } else {
                        ForEach(viewModel.filteredCountries) { country in
                            CountryRow(
                                country: country,
                                count: viewModel.matchCount(for: country),
                                isFavorite: preferences.isFavorite(country.name)
                            )
                            .tag(country)
                            .contextMenu {
                                if preferences.isFavorite(country.name) {
                                    Button {
                                        preferences.toggleFavorite(country.name)
                                    } label: {
                                        Label("Remove from Favorites", systemImage: "star.slash")
                                    }
                                } else {
                                    Button {
                                        preferences.toggleFavorite(country.name)
                                    } label: {
                                        Label("Add “\(country.name)” to Favorites", systemImage: "star")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        }
        .searchable(text: $viewModel.searchText, placement: .sidebar, prompt: "Filter countries")
        .navigationTitle("Countries")
    }
}

private struct CountryRow: View {
    let country: Country
    let count: Int
    var isFavorite: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            Text(country.flagEmoji)
                .font(.title3)
            Text(country.name)
                .lineLimit(1)
            if isFavorite {
                Image(systemName: "star.fill")
                    .font(.caption2)
                    .foregroundStyle(.yellow)
                    .help("Favorite")
            }
            Spacer(minLength: 8)
            Text("\(count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(.quaternary, in: Capsule())
        }
        .padding(.vertical, 1)
    }
}
