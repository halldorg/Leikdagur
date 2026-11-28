import LeikdagurCore
import SwiftUI

/// On-demand detail for one fixture, hydrated from a single `/fixtures?id=` call.
/// Tabs appear only for the data the league actually provides.
struct MatchDetailView: View {
    let match: Match

    @Environment(FixturesViewModel.self) private var viewModel
    @Environment(\.dismiss) private var dismiss

    @State private var detail: MatchDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedTab: DetailTab?

    private enum DetailTab: String, CaseIterable, Identifiable {
        case timeline = "Timeline"
        case lineups = "Lineups"
        case stats = "Stats"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .frame(width: 470, height: 560)
        .task { await load() }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                CrestImage(url: match.league.logoURL, size: 18)
                Text(match.league.name)
                    .font(.headline)
                    .lineLimit(1)
                if let round = match.league.round, !round.isEmpty {
                    Text(round).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Close")
            }

            HStack(alignment: .top, spacing: 12) {
                teamColumn(match.home, isWinner: match.outcome == .home)
                VStack(spacing: 3) {
                    Text(scoreOrTime)
                        .font(.title.weight(.bold).monospacedDigit())
                    Text(match.status.long)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(minWidth: 96)
                teamColumn(match.away, isWinner: match.outcome == .away)
            }

            if let venue = match.venueName {
                Text(venue + (match.venueCity.map { ", \($0)" } ?? ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
    }

    private func teamColumn(_ team: Team, isWinner: Bool) -> some View {
        VStack(spacing: 8) {
            CrestImage(url: team.logoURL, size: 44)
            Text(team.name)
                .font(.callout.weight(isWinner ? .semibold : .regular))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity)
    }

    private var scoreOrTime: String {
        match.scoreText ?? DisplayFormat.kickoffTime(match.kickoff, timezone: viewModel.timezone)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView("Loading match details…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            ContentUnavailableView("Couldn’t load details",
                                   systemImage: "wifi.exclamationmark",
                                   description: Text(errorMessage))
        } else if availableTabs.isEmpty {
            ContentUnavailableView("No match details",
                                   systemImage: "rectangle.on.rectangle.slash",
                                   description: Text("This competition doesn’t provide events, lineups, or statistics for this match."))
        } else {
            VStack(spacing: 0) {
                Picker("", selection: tabSelection) {
                    ForEach(availableTabs) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                Divider()
                ScrollView { tabBody }
            }
        }
    }

    private var availableTabs: [DetailTab] {
        guard let detail else { return [] }
        var tabs: [DetailTab] = []
        if !detail.events.isEmpty { tabs.append(.timeline) }
        if !detail.lineups.isEmpty { tabs.append(.lineups) }
        if !detail.statistics.isEmpty { tabs.append(.stats) }
        return tabs
    }

    private var tabSelection: Binding<DetailTab> {
        Binding(
            get: { selectedTab ?? availableTabs.first ?? .timeline },
            set: { selectedTab = $0 }
        )
    }

    @ViewBuilder
    private var tabBody: some View {
        switch selectedTab ?? availableTabs.first {
        case .timeline: timelineView
        case .lineups: lineupsView
        case .stats: statsView
        case .none: EmptyView()
        }
    }

    // MARK: Timeline

    private var timelineView: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(detail?.events ?? []) { event in
                HStack(alignment: .top, spacing: 10) {
                    Text(event.minuteText ?? "")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .frame(width: 40, alignment: .trailing)
                    Image(systemName: eventIcon(event))
                        .foregroundStyle(eventColor(event))
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.playerName ?? event.detail)
                            .font(.callout)
                        if let secondary = event.secondaryText {
                            Text(secondary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 6)
                    if let teamName = event.teamName {
                        Text(teamName).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                Divider()
            }
        }
        .padding(.bottom, 6)
    }

    private func eventIcon(_ event: MatchEvent) -> String {
        switch event.type.lowercased() {
        case "goal": return "soccerball"
        case "card": return "square.fill"
        case "subst": return "arrow.left.arrow.right"
        case "var": return "tv"
        default: return "circle.fill"
        }
    }

    private func eventColor(_ event: MatchEvent) -> Color {
        switch event.type.lowercased() {
        case "goal": return .green
        case "card": return event.detail.lowercased().contains("red") ? .red : .yellow
        case "subst": return .blue
        default: return .secondary
        }
    }

    // MARK: Lineups

    private var lineupsView: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(detail?.lineups ?? []) { lineup in
                VStack(alignment: .leading, spacing: 5) {
                    Text(lineup.teamName).font(.headline).lineLimit(1)
                    if let formation = lineup.formation {
                        Text(formation).font(.caption).foregroundStyle(.secondary)
                    }
                    sectionLabel("Starting XI")
                    ForEach(lineup.startXI) { playerRow($0) }
                    if !lineup.substitutes.isEmpty {
                        sectionLabel("Substitutes")
                        ForEach(lineup.substitutes) { playerRow($0) }
                    }
                    if let coach = lineup.coachName {
                        Text("Coach: \(coach)").font(.caption).foregroundStyle(.secondary).padding(.top, 6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 6)
    }

    private func playerRow(_ player: LineupPlayer) -> some View {
        HStack(spacing: 6) {
            Text(player.number.map { "\($0)" } ?? "–")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 20, alignment: .trailing)
            Text(player.name).font(.callout).lineLimit(1)
            Spacer(minLength: 4)
            if let position = player.position {
                Text(position).font(.caption2).foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: Stats

    @ViewBuilder
    private var statsView: some View {
        let stats = detail?.statistics ?? []
        if stats.count == 2 {
            let home = stats[0]
            let away = stats[1]
            LazyVStack(spacing: 0) {
                ForEach(orderedStatLabels(home, away), id: \.self) { label in
                    let homeValue = home.items.first { $0.label == label }?.value ?? "—"
                    let awayValue = away.items.first { $0.label == label }?.value ?? "—"
                    HStack {
                        Text(homeValue)
                            .font(.callout.monospacedDigit().weight(.semibold))
                            .frame(width: 64, alignment: .leading)
                        Text(label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                        Text(awayValue)
                            .font(.callout.monospacedDigit().weight(.semibold))
                            .frame(width: 64, alignment: .trailing)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    Divider()
                }
            }
            .padding(.bottom, 6)
        } else {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(stats) { team in
                    Text(team.teamName).font(.headline).padding(.horizontal, 16).padding(.top, 8)
                    ForEach(team.items) { item in
                        HStack {
                            Text(item.label).font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text(item.value).font(.callout.monospacedDigit())
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    /// Labels across both teams (home order first, then any away-only labels) so no
    /// row is dropped and the ForEach ids stay unique.
    private func orderedStatLabels(_ home: TeamMatchStats, _ away: TeamMatchStats) -> [String] {
        var seen = Set<String>()
        var labels: [String] = []
        for item in home.items + away.items where seen.insert(item.label).inserted {
            labels.append(item.label)
        }
        return labels
    }

    // MARK: Load

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            detail = try await viewModel.loadDetail(id: match.id)
            selectedTab = availableTabs.first
        } catch {
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
        isLoading = false
    }
}
