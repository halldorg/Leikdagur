import LeikdagurCore
import SwiftUI

struct MatchListView: View {
    @Environment(FixturesViewModel.self) private var viewModel
    @State private var selectedMatch: Match?

    var body: some View {
        let sections = viewModel.leagueSections

        if sections.isEmpty {
            EmptyDayView(
                country: viewModel.selectedCountry?.name,
                timezone: viewModel.timezone,
                date: viewModel.selectedDate
            )
        } else {
            List {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.matches) { match in
                            MatchRowView(match: match, timezone: viewModel.timezone)
                                .listRowSeparator(.visible)
                                .contentShape(Rectangle())
                                .onTapGesture { selectedMatch = match }
                        }
                    } header: {
                        LeagueHeader(league: section.league)
                    }
                }
            }
            .listStyle(.inset)
            .safeAreaInset(edge: .top, spacing: 0) {
                DayHeader(
                    country: viewModel.selectedCountry,
                    date: viewModel.selectedDate,
                    timezone: viewModel.timezone,
                    matchCount: viewModel.matchesForSelectedCountry.count
                )
            }
            .sheet(item: $selectedMatch) { match in
                MatchDetailView(match: match)
            }
        }
    }
}

private struct DayHeader: View {
    let country: Country?
    let date: Date
    let timezone: TimeZone
    let matchCount: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let country {
                Text(country.flagEmoji)
                Text(country.name)
                    .font(.title2.weight(.semibold))
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(DisplayFormat.fullDay(date, timezone: timezone))
                    .font(.subheadline)
                Text("\(matchCount) \(matchCount == 1 ? "match" : "matches")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

private struct LeagueHeader: View {
    let league: League

    var body: some View {
        HStack(spacing: 8) {
            CrestImage(url: league.logoURL, size: 18)
            Text(league.name)
                .font(.headline)
            if let round = league.round, !round.isEmpty {
                Text(round)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}
