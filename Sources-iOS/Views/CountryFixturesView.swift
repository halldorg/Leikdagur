import LeikdagurCore
import SwiftUI

/// One country's fixtures for the selected day, grouped into league sections —
/// pushed from the country browser. Reads `leagueSections(for:)` so it's tied to the
/// country it was opened for, not the model's reconciled `selectedCountry`. Shares
/// the day pager and match-detail sheet with the favorites screen.
struct CountryFixturesView: View {
    @Environment(FixturesViewModel.self) private var model
    let country: Country
    @State private var selectedMatch: Match?

    private var sections: [LeagueSection] { model.leagueSections(for: country) }

    var body: some View {
        content
            .navigationTitle(country.name)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) { DayPager() }
            .refreshable { await model.refreshAndPublish() }
            .sheet(item: $selectedMatch) { MatchDetailSheet(match: $0) }
            .toolbar {
                if model.isRevalidating {
                    ToolbarItem(placement: .topBarTrailing) {
                        ProgressView().controlSize(.small)
                    }
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        // A failed refresh must read as an error, not as "this country has no games".
        if case .failed(let text) = model.state {
            ContentUnavailableView("Couldn’t load", systemImage: "wifi.exclamationmark",
                                   description: Text(text))
        } else if model.state == .loading && (model.allMatches.isEmpty || !model.isContentForSelectedDay) {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if sections.isEmpty {
            ContentUnavailableView {
                Label("No matches", systemImage: "calendar")
            } description: {
                Text(emptyDetail)
            }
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
                        leagueHeader(section.league)
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    private var emptyDetail: String {
        switch model.dayOffsetFromToday {
        case 0: return "No fixtures for \(country.name) today."
        case ..<0: return "No fixtures on this day."
        default: return "No fixtures scheduled yet."
        }
    }

    private func leagueHeader(_ league: League) -> some View {
        HStack(spacing: 8) {
            CrestImage(url: league.logoURL, size: 18)
            Text(league.name).font(.subheadline.weight(.semibold))
            if let round = league.round, !round.isEmpty {
                Text("· \(round)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .textCase(nil)
    }
}
