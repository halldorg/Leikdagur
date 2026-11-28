import LeikdagurCore
import SwiftUI

/// The menu-bar panel: today's fixtures across the user's favorite countries, with
/// a way into the full browser window. Refreshes on appearance and on demand only.
struct MenuBarContentView: View {
    /// Show up to this many games before the list stops.
    private static let maxVisibleGames = 16

    @Environment(FixturesViewModel.self) private var model
    @Environment(APIKeyStore.self) private var apiKeyStore
    @Environment(PreferencesStore.self) private var preferences
    @Environment(QuotaStore.self) private var quota
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            footer
        }
        .frame(width: 340)
        .onExitCommand { dismiss() }
        .background {
            // Esc dismisses the panel. A `.cancelAction` key equivalent fires
            // regardless of which control has focus (`onExitCommand` only covers
            // the focused-responder path).
            Button("") { dismiss() }
                .keyboardShortcut(.cancelAction)
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)

            // Keyboard paging. Deliberately NOT gated on canStep* — a disabled
            // button's key equivalent stops firing; `step()` clamps internally, so
            // these stay live while the visible chevrons grey out at the bounds.
            hiddenKey(.leftArrow) { Task { await model.step(-1) } }
            hiddenKey(.rightArrow) { Task { await model.step(1) } }
            hiddenKey("t") { Task { await model.goToToday() } }
        }
        // MenuBarExtra(.window) recreates this content view on every panel open, so
        // `.task` re-fires each time — which is what resets the pager back to today.
        .task { await onAppear() }
    }

    /// A zero-size, invisible button whose only job is to host a keyboard shortcut.
    private func hiddenKey(_ key: KeyEquivalent, action: @escaping () -> Void) -> some View {
        Button("", action: action)
            .keyboardShortcut(key, modifiers: [])
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "soccerball")
                .font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text(headerTitle)
                    .font(.headline)
                    .lineLimit(1)
                // The concrete date for the *selected* day (was wrongly pinned to today).
                Text(DisplayFormat.mediumDay(model.selectedDate, timezone: model.timezone))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            dayStepper
        }
        .padding(12)
    }

    /// ‹ relative-day › day pager. Chevrons stay put (greyed at the ±7 bounds); the
    /// center names the day and doubles as the "jump to today" button when off-today.
    private var dayStepper: some View {
        HStack(spacing: 2) {
            Button { Task { await model.step(-1) } } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(!model.canStepBackward)
            .help("Previous day (←)")

            dayLabel
                .frame(width: 78)

            Button { Task { await model.step(1) } } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(!model.canStepForward)
            .help("Next day (→)")
        }
        .buttonStyle(.borderless)
    }

    /// Always a Button (stable view identity — no Text↔Button swap as the day
    /// changes), disabled and muted on today, a tappable "jump home" tint off-today.
    private var dayLabel: some View {
        let showingToday = model.isShowingToday
        return Button { Task { await model.goToToday() } } label: {
            Text(DisplayFormat.relativeDay(model.selectedDate, timezone: model.timezone))
                .font(.caption.weight(showingToday ? .medium : .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(showingToday ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
        .disabled(showingToday)
        .help(showingToday ? "Today" : "Jump to today (T)")
    }

    private var headerTitle: String {
        let favorites = preferences.sortedFavorites
        if favorites.count == 1 { return favorites[0] }
        if favorites.isEmpty { return "Leikdagur" }
        return "Favorites"
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if !apiKeyStore.hasKey {
            message("Add your API-Football key", systemImage: "key",
                    detail: "Open Leikdagur to add your key and start seeing fixtures.")
        } else if !preferences.hasFavorites {
            message("No favorite countries", systemImage: "star",
                    detail: "Open Leikdagur and right-click a country → “Add to Favorites” to show its fixtures here.")
        } else if case .failed(let text) = model.state {
            message("Couldn’t load", systemImage: "wifi.exclamationmark", detail: text)
        } else if model.state == .loading && (model.allMatches.isEmpty || !model.isContentForSelectedDay) {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
        } else if favoriteSections.isEmpty {
            message("No matches", systemImage: "calendar.badge.exclamationmark", detail: emptyDetail)
        } else {
            matchList
        }
    }

    /// Empty-state copy keyed to which day is being viewed.
    private var emptyDetail: String {
        switch model.dayOffsetFromToday {
        case 0: return "None of your favorite countries have fixtures today."
        case ..<0: return "None of your favorite countries played on this day."
        default: return "No fixtures scheduled for your favorite countries yet."
        }
    }

    private var favoriteSections: [CountryMatches] {
        model.favoriteCountryMatches(limit: Self.maxVisibleGames)
    }

    /// Sizes to content (up to ~16 matches), clamped to the screen height.
    private var matchList: some View {
        let screenCap = max((NSScreen.main?.visibleFrame.height ?? 900) - 200, 240)
        return countrySectionList
            .frame(maxHeight: screenCap, alignment: .top)
    }

    private var countrySectionList: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(favoriteSections) { section in
                HStack(spacing: 6) {
                    Text(section.country.flagEmoji)
                    Text(section.country.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Text("\(section.matches.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 2)

                ForEach(section.matches) { match in
                    MenuMatchRow(match: match, timezone: model.timezone)
                        .padding(.horizontal, 12)
                }
            }
        }
        .padding(.bottom, 6)
    }

    private func message(_ title: String, systemImage: String, detail: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            Button {
                openBrowser()
            } label: {
                Label("Open Leikdagur", systemImage: "macwindow")
            }

            Spacer()

            if model.isRevalidating {
                ProgressView()
                    .controlSize(.mini)
                    .help("Updating live scores…")
            }

            if let usage = usageText {
                HStack(spacing: 4) {
                    if let band = quota.band {
                        BudgetDot(band: band)
                    }
                    Text(usage)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .help(quota.band?.label ?? "API requests remaining today")
            }

            Button {
                Task { await refreshCurrentDay() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            // Also while a load is on the wire: a second press would cancel that
            // request (already billed) and issue it again.
            .disabled(!apiKeyStore.hasKey || model.state == .loading || model.isRevalidating)
            .help("Refresh this day’s fixtures")

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .help("Quit Leikdagur")
        }
        .buttonStyle(.borderless)
        .padding(12)
    }

    /// "remaining/limit" requests for today, from the last response's headers.
    private var usageText: String? {
        guard let snapshot = quota.latest,
              let remaining = snapshot.dailyRemaining,
              let limit = snapshot.dailyLimit else { return nil }
        return "\(remaining)/\(limit)"
    }

    // MARK: Actions

    /// On each panel appearance: sync favorites and snap back to today (the panel is
    /// a glance surface — it shouldn't reopen on a day you paged to hours ago). Today
    /// is usually warm, so this is typically free; a stale today quietly revalidates.
    private func onAppear() async {
        model.favoriteCountryNames = preferences.favoriteCountryNames
        model.hideFriendlies = preferences.hideFriendlies
        guard apiKeyStore.hasKey else { return }
        await model.goToToday()
    }

    /// Force-refetch the day currently being viewed (the footer refresh button).
    private func refreshCurrentDay() async {
        guard apiKeyStore.hasKey else { return }
        model.favoriteCountryNames = preferences.favoriteCountryNames
        model.hideFriendlies = preferences.hideFriendlies
        await model.load(forceRefresh: true)
    }

    private func openBrowser() {
        AppDelegate.activateRegular()
        openWindow(id: WindowID.browser)
        dismiss()   // close the menu-bar panel once the window is up
    }
}

/// A compact, two-line match row sized for the narrow menu-bar panel: status on
/// the left, home and away stacked so each team name gets a full line (the wide
/// `MatchRowView` truncates names badly at this width).
private struct MenuMatchRow: View {
    let match: Match
    let timezone: TimeZone

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(badgeText)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(badgeColor)
                .frame(width: 46, alignment: .leading)

            VStack(spacing: 3) {
                teamLine(match.home, goals: match.homeGoals, isWinner: match.outcome == .home)
                teamLine(match.away, goals: match.awayGoals, isWinner: match.outcome == .away)
            }
        }
        .padding(.vertical, 3)
        .help(match.status.long)
    }

    private func teamLine(_ team: Team, goals: Int?, isWinner: Bool) -> some View {
        HStack(spacing: 6) {
            CrestImage(url: team.logoURL, size: 16)
            Text(team.name)
                .font(.callout.weight(isWinner ? .semibold : .regular))
                .lineLimit(1)
            Spacer(minLength: 6)
            if match.status.hasStarted, let goals {
                Text("\(goals)")
                    .font(.callout.weight(.semibold).monospacedDigit())
                    .foregroundStyle(isWinner ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            }
        }
    }

    private var badgeText: String {
        switch match.status.phase {
        case .scheduled: return DisplayFormat.kickoffTime(match.kickoff, timezone: timezone)
        case .live: return match.status.elapsed.map { "\($0)'" } ?? "LIVE"
        case .halftime: return "HT"
        case .finished, .cancelled, .unknown: return match.status.short
        case .postponed: return "PST"
        case .suspended: return "SUSP"
        }
    }

    private var badgeColor: Color {
        switch match.status.phase {
        case .live, .halftime: return .green
        case .finished: return .secondary
        case .scheduled: return .accentColor
        case .postponed, .suspended: return .orange
        case .cancelled: return .red
        case .unknown: return .secondary
        }
    }
}
