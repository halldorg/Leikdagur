import LeikdagurCore
import SwiftUI
import WatchKit

/// The watch's single screen: live favorite games front and center, next
/// kickoffs when nothing is on, today's finals tucked below. No polling: the API
/// is hit by the refresh button, a wrist shake, and coming to the front when
/// that can show something new.
struct LiveBoardView: View {
    @Environment(LiveBoardViewModel.self) private var board
    @Environment(APIKeyStore.self) private var apiKeyStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var shake = ShakeDetector()

    var body: some View {
        NavigationStack {
            Group {
                if !apiKeyStore.hasKey {
                    setupPrompt
                } else {
                    boardList
                }
            }
            .navigationTitle("Leikdagur")
            .navigationDestination(for: Match.self) { WatchMatchDetailView(match: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(!apiKeyStore.hasKey || board.state == .loading || board.isRefreshing)
                }
            }
        }
        // Coming to the front — a launch, but also every wrist raise while the app
        // is showing — loads only when it can show something new: the first board
        // of the day, or a favorite in play or due, at most every few minutes, and
        // never on a red budget. Shake-to-refresh is armed only while frontmost.
        .task(id: scenePhase) {
            guard scenePhase == .active else {
                shake.stop()
                return
            }
            shake.start {
                WKInterfaceDevice.current().play(.click)
                Task { await refresh() }
            }
            guard apiKeyStore.hasKey else { return }
            await board.loadOnActivation(band: SharedQuota.band())
            board.publishComplications()
        }
        // A favorite scored since the last refresh — make the wrist notice.
        .onChange(of: board.goalEvents) { _, events in
            guard !events.isEmpty else { return }
            WKInterfaceDevice.current().play(.notification)
        }
    }

    /// The explicit pull: always hits the API (bypasses the freshness window).
    private func refresh() async {
        guard apiKeyStore.hasKey else { return }
        await board.load(forceRefresh: true)
        board.publishComplications()
    }

    // MARK: - Board

    private var boardList: some View {
        List {
            if board.state == .loading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            } else if case .failed(let message) = board.state {
                emptyRow(icon: "wifi.exclamationmark", title: "Couldn't load", detail: message)
            } else if board.isEmpty {
                emptyRow(icon: "soccerball",
                         title: "No games today",
                         detail: board.favoriteCountryNames.isEmpty
                             ? "Pick favorite countries in Leikdagur on your iPhone."
                             : "None of your favorites play today.")
            }

            if !board.live.isEmpty {
                Section("Live") {
                    ForEach(board.live) { row($0) }
                }
            }
            if !board.upNext.isEmpty {
                Section("Up Next") {
                    ForEach(board.upNext) { row($0) }
                }
            }
            if !board.earlier.isEmpty {
                Section("Earlier") {
                    ForEach(board.earlier) { row($0) }
                }
            }

            // With no automatic refresh, honesty about freshness matters: show
            // when the data was pulled and how to pull again.
            if let fetchedAt = board.fetchedAt {
                VStack(spacing: 1) {
                    Text("Updated \(fetchedAt, style: .time)")
                    Text("Shake or tap ↻ to refresh")
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
        }
    }

    private func row(_ match: Match) -> some View {
        NavigationLink(value: match) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    MatchStatusBadge(match: match)
                    Spacer(minLength: 2)
                    Text(match.league.name)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                teamLine(name: match.home.name, goals: match.homeGoals, dimmed: match.outcome == .away)
                teamLine(name: match.away.name, goals: match.awayGoals, dimmed: match.outcome == .home)
                // Kickoff countdown for upcoming games; self-updating, no timer.
                if match.status.phase == .scheduled {
                    Text(match.kickoff, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listRowBackground(
            RoundedRectangle(cornerRadius: 10)
                .fill(match.status.isLive ? Color.green.opacity(0.16) : Color.white.opacity(0.07))
        )
    }

    private func teamLine(name: String, goals: Int?, dimmed: Bool) -> some View {
        HStack {
            Text(name)
                .font(.footnote)
                .lineLimit(1)
                .foregroundStyle(dimmed ? .secondary : .primary)
            Spacer(minLength: 4)
            if let goals {
                Text("\(goals)")
                    .font(.footnote.monospacedDigit().weight(.semibold))
                    .foregroundStyle(dimmed ? .secondary : .primary)
            }
        }
    }

    // MARK: - Empty / setup states

    private var setupPrompt: some View {
        VStack(spacing: 8) {
            Image(systemName: "iphone.and.arrow.forward")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("Open Leikdagur on your iPhone")
                .font(.headline)
                .multilineTextAlignment(.center)
            Text("Your API key and favorites sync over automatically.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal)
    }

    private func emptyRow(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
    }
}

/// The little leading badge on every row: ticking minute while live, kickoff time
/// when scheduled, the provider code (FT/PST/…) otherwise.
struct MatchStatusBadge: View {
    let match: Match

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(color)
    }

    private var text: String {
        switch match.status.phase {
        case .scheduled:
            return DisplayFormat.kickoffTime(match.kickoff, timezone: .current)
        case .live:
            return match.status.elapsed.map { "\($0)′" } ?? "LIVE"
        case .halftime:
            return "HT"
        default:
            return match.status.short
        }
    }

    private var color: Color {
        switch match.status.phase {
        case .live, .halftime: return .green
        case .scheduled: return .accentColor
        case .postponed, .suspended: return .orange
        case .cancelled: return .red
        default: return .secondary
        }
    }
}
