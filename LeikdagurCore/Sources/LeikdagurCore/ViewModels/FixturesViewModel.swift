import Foundation
import Observation

/// Drives the main screen: owns the selected date/country, fetches fixtures for a
/// date once, then derives the country list and per-country matches locally so
/// switching countries costs zero API requests.
@MainActor
@Observable
public final class FixturesViewModel {
    public enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    // Inputs
    public var selectedDate: Date
    public var selectedCountry: Country?
    public var searchText: String = ""
    /// Countries the user has favorited (mirrors `PreferencesStore`). Favorites are
    /// pinned to the top of the sidebar and drive the menu-bar panel.
    public var favoriteCountryNames: Set<String> = []
    /// Leave friendlies/exhibitions out of every derived list (mirrors
    /// `PreferencesStore`). Applied to the cached matches, so toggling re-filters
    /// without a network fetch.
    public var hideFriendlies: Bool = true

    // Outputs
    public private(set) var state: LoadState = .idle
    public private(set) var allMatches: [Match] = []
    public private(set) var availableCountries: [Country] = []

    public let timezone: TimeZone
    private let service: FootballService
    /// Cached for the session — the country directory rarely changes intraday.
    private var countryIndex: [String: Country] = [:]
    /// Per-fixture detail cache so re-opening a match's detail spends no new request.
    /// Only a finished fixture's detail is settled for the session; anything else is
    /// kept for `liveTTL`, so a live match re-opened later shows its newer events.
    private var detailCache: [Int: DetailCache] = [:]
    /// Per-day fixtures cache so paging back to a visited day spends no request.
    /// Keyed by `DayKey` (`yyyy-MM-dd` in `timezone`) — the same string the request
    /// uses — so an entry always matches the day actually fetched.
    private var dayCache: [String: DayCache] = [:]
    /// The day whose fixtures currently populate `allMatches` (nil = none/cleared).
    public private(set) var loadedDayKey: String?
    /// True while today's already-shown fixtures are being silently revalidated.
    public private(set) var isRevalidating = false
    /// Serialises overlapping loads so a single trigger can't double-fetch.
    private var loadTask: Task<Void, Never>?
    /// The day the in-flight `loadTask` is loading (nil when none is running).
    private var loadingDayKey: String?
    /// Wall clock, injected so time-dependent freshness/rollover logic is testable.
    private let now: () -> Date

    /// How long today's fixtures stay "fresh" before a quiet revalidation (live scores).
    private static let liveTTL: TimeInterval = 60
    /// How far the menu-bar pager may step from today, each way.
    public static let pagingRange = -7...7

    private struct DayCache {
        var matches: [Match]
        var fetchedAt: Date
        /// The day (key) on which this snapshot was captured. A day fetched *before*
        /// its own date had ended (e.g. a future fixture list with no scores, or a
        /// still-live "today") is not yet settled, so it must not be trusted once it
        /// becomes a past day.
        var fetchedDayKey: String
    }

    private struct DetailCache {
        var detail: MatchDetail
        var fetchedAt: Date
        /// The fixture was finished when this was fetched — nothing more will arrive.
        var isFinal: Bool
    }
    /// Shared in-flight `/countries` fetch so concurrent loads issue it once.
    private var countriesTask: Task<[String: Country], Never>?

    public init(
        service: FootballService,
        timezone: TimeZone = .current,
        date: Date = Date(),
        favoriteCountryNames: Set<String> = [],
        hideFriendlies: Bool = true,
        now: @escaping () -> Date = { Date() }
    ) {
        self.service = service
        self.timezone = timezone
        self.selectedDate = date
        self.favoriteCountryNames = favoriteCountryNames
        self.hideFriendlies = hideFriendlies
        self.now = now
    }

    // MARK: Derived

    /// `allMatches` with friendlies removed when the user has opted to hide them.
    /// Every country/section/count derivation reads this, never `allMatches`
    /// directly, so the filter applies uniformly across both views. Computed (not
    /// stored) so flipping `hideFriendlies` re-projects the cached matches for free.
    private var visibleMatches: [Match] {
        hideFriendlies ? allMatches.filter { !$0.league.isFriendly } : allMatches
    }

    public var filteredCountries: [Country] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = query.isEmpty
            ? availableCountries
            : availableCountries.filter { $0.name.localizedCaseInsensitiveContains(query) }

        // Pin favorites to the top (each group keeps the busiest-first order).
        guard !favoriteCountryNames.isEmpty else { return base }
        let favorites = base.filter { favoriteCountryNames.contains($0.name) }
        let others = base.filter { !favoriteCountryNames.contains($0.name) }
        return favorites + others
    }

    /// Whether `country` is one of the user's favorites.
    public func isFavorite(_ country: Country) -> Bool {
        favoriteCountryNames.contains(country.name)
    }

    public func matchCount(for country: Country) -> Int {
        visibleMatches.reduce(into: 0) { $0 += ($1.league.country == country.name ? 1 : 0) }
    }

    public var matchesForSelectedCountry: [Match] {
        guard let country = selectedCountry else { return [] }
        return visibleMatches.filter { $0.league.country == country.name }
    }

    /// Matches for the selected country grouped into league sections, leagues
    /// ordered by their earliest kickoff so the day reads top-to-bottom.
    public var leagueSections: [LeagueSection] {
        sectioned(matchesForSelectedCountry)
    }

    /// League sections for a *specific* country's matches on the loaded day, independent
    /// of `selectedCountry` — so a pushed per-country screen stays put across the reloads
    /// that reconcile the selection. Same grouping as `leagueSections`.
    public func leagueSections(for country: Country) -> [LeagueSection] {
        sectioned(visibleMatches.filter { $0.league.country == country.name })
    }

    /// Group matches into kickoff-ordered league sections.
    /// Group by competition + round, NOT the whole `League` value. World Cup
    /// group-stage fixtures share one league id but carry different rounds (and
    /// sometimes noisy logo/season fields), so grouping on the full struct splits
    /// them into separate sections that then collide on `league.id` in the view's
    /// `ForEach` — which renders one section repeatedly and drops the others.
    private func sectioned(_ matches: [Match]) -> [LeagueSection] {
        let grouped = Dictionary(grouping: matches) {
            LeagueGroupKey(id: $0.league.id, round: $0.league.round)
        }
        return grouped
            .map { _, matches in
                let sorted = matches.sorted { $0.kickoff < $1.kickoff }
                return LeagueSection(league: sorted[0].league, matches: sorted)
            }
            .sorted { lhs, rhs in
                let l = lhs.matches.first?.kickoff ?? .distantFuture
                let r = rhs.matches.first?.kickoff ?? .distantFuture
                if l != r { return l < r }
                return lhs.league.name < rhs.league.name
            }
    }

    /// Every favorite country's matches for the loaded day, grouped by country
    /// (busiest country first, each country's matches by kickoff). Uncapped — unlike
    /// `favoriteCountryMatches(limit:)`, which the glanceable menu-bar panel uses, the
    /// iOS main screen shows the full day. Countries with no fixtures are omitted.
    public var favoriteCountrySections: [CountryMatches] {
        availableCountries
            .filter { favoriteCountryNames.contains($0.name) }
            .compactMap { country in
                let matches = visibleMatches
                    .filter { $0.league.country == country.name }
                    .sorted { $0.kickoff < $1.kickoff }
                return matches.isEmpty ? nil : CountryMatches(country: country, matches: matches)
            }
    }

    /// Today's matches across favorite countries (each country's matches sorted by
    /// kickoff, countries busiest-first), capped at `limit` matches total — the data
    /// the menu-bar panel renders.
    public func favoriteCountryMatches(limit: Int) -> [CountryMatches] {
        var sections: [CountryMatches] = []
        var total = 0
        for country in availableCountries where favoriteCountryNames.contains(country.name) {
            if total >= limit { break }
            let matches = visibleMatches
                .filter { $0.league.country == country.name }
                .sorted { $0.kickoff < $1.kickoff }
            let take = Array(matches.prefix(limit - total))
            if !take.isEmpty {
                sections.append(CountryMatches(country: country, matches: take))
                total += take.count
            }
        }
        return sections
    }

    // MARK: Actions

    /// Overlapping triggers (e.g. entering a key while the onboarding `.task` also
    /// fires, or a deep link landing as the reload task restarts) collapse into a
    /// single effective fetch rather than racing on shared state. A load for the day
    /// already being loaded joins that load — cancelling it would abandon a request
    /// the provider has already billed and then issue it again. A load for another
    /// day, or a `forceRefresh`, cancels the in-flight one and starts fresh. A warm,
    /// fresh day is served from cache for free; `forceRefresh` bypasses that.
    public func load(forceRefresh: Bool = false) async {
        let key = dayKey(for: selectedDate)
        if !forceRefresh, let inFlight = loadTask, loadingDayKey == key {
            await inFlight.value
            return
        }
        loadTask?.cancel()
        let task = Task { await performLoad(forceRefresh: forceRefresh) }
        loadTask = task
        loadingDayKey = key
        await task.value
        // Only clear our own registration — a later load may have replaced it.
        if loadTask == task {
            loadTask = nil
            loadingDayKey = nil
        }
    }

    // MARK: Day paging

    /// `yyyy-MM-dd` for `date` in the model's timezone.
    private func dayKey(for date: Date) -> String {
        DayKey.string(for: date, timezone: timezone)
    }

    /// Whole days from today to the selected day (negative = past), in `timezone`.
    public var dayOffsetFromToday: Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timezone
        return cal.dateComponents(
            [.day], from: cal.startOfDay(for: now()), to: cal.startOfDay(for: selectedDate)
        ).day ?? 0
    }

    public var isShowingToday: Bool { dayKey(for: selectedDate) == dayKey(for: now()) }
    /// Whether `allMatches` actually belongs to the selected day — gates the spinner
    /// so a previous day's rows never linger under a new day's header.
    public var isContentForSelectedDay: Bool { loadedDayKey == dayKey(for: selectedDate) }
    public var canStepBackward: Bool { dayOffsetFromToday > Self.pagingRange.lowerBound }
    public var canStepForward: Bool { dayOffsetFromToday < Self.pagingRange.upperBound }

    /// Step the selected day by `days`, clamped to `pagingRange`, then load.
    /// Recomputed from today (not the current selection) so repeated steps can't
    /// drift, and anchored at noon so adding whole days is DST-safe.
    public func step(_ days: Int) async {
        let target = min(
            max(dayOffsetFromToday + days, Self.pagingRange.lowerBound),
            Self.pagingRange.upperBound
        )
        guard target != dayOffsetFromToday else { return }   // already at the fence
        guard let date = dayFromToday(offset: target) else { return }
        selectedDate = date
        await load()
    }

    /// Snap back to today and load (cache-aware).
    public func goToToday() async {
        if let today = dayFromToday(offset: 0) { selectedDate = today }
        await load()
    }

    /// A noon-anchored date `offset` whole days from today in `timezone`.
    private func dayFromToday(offset: Int) -> Date? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timezone
        let noonToday = cal.date(bySettingHour: 12, minute: 0, second: 0, of: now())
        return cal.date(byAdding: .day, value: offset, to: noonToday ?? now())
    }

    /// Whether a cached day can be served without refetching. Freshness follows the
    /// data's immutability gradient *relative to when it was captured*:
    /// - today → live scores, so only fresh within `liveTTL`;
    /// - a future day → its fixture list is stable for the session;
    /// - a past day → trustworthy only if it was captured *after* that day ended
    ///   (`fetchedDayKey > key`). A day fetched while still future/live (no final
    ///   scores) is therefore refetched once it rolls into the past — which also
    ///   covers the midnight "today became yesterday" case without separate eviction.
    private func cacheIsFresh(_ entry: DayCache, key: String) -> Bool {
        let todayKey = dayKey(for: now())
        if key == todayKey {
            return now().timeIntervalSince(entry.fetchedAt) < Self.liveTTL
        }
        if key > todayKey { return true }
        return entry.fetchedDayKey > key
    }

    /// Fetches rich detail for a single fixture — one request, only on explicit
    /// user action (opening a match). Independent of the list's load state.
    ///
    /// A finished fixture's detail is cached for the session. Anything else (live,
    /// or not started — lineups land shortly before kickoff) is only reused within
    /// `liveTTL`, and a failed refetch falls back to the copy already held.
    public func loadDetail(id: Int) async throws -> MatchDetail {
        let cached = detailCache[id]
        if let cached, cached.isFinal || now().timeIntervalSince(cached.fetchedAt) < Self.liveTTL {
            return cached.detail
        }
        do {
            let detail = try await service.fixtureDetail(id: id)
            detailCache[id] = DetailCache(detail: detail, fetchedAt: now(), isFinal: isFinished(fixtureID: id))
            return detail
        } catch {
            if let cached { return cached.detail }
            throw error
        }
    }

    /// Whether the fixtures the model holds (on screen, or any cached day) show this
    /// fixture as finished. Unknown fixtures count as not finished.
    private func isFinished(fixtureID id: Int) -> Bool {
        if let match = allMatches.first(where: { $0.id == id }) {
            return match.status.phase == .finished
        }
        for entry in dayCache.values {
            if let match = entry.matches.first(where: { $0.id == id }) {
                return match.status.phase == .finished
            }
        }
        return false
    }

    /// Today's cached fixtures (matches + when they were fetched), independent of which
    /// day is on screen — so a favorites/filter change while viewing another day can
    /// still republish *today's* widget snapshot. Nil if today was never loaded this
    /// session, so the caller leaves the existing snapshot for the next today-load.
    public func cachedTodayForWidget() -> (matches: [Match], fetchedAt: Date)? {
        guard let entry = dayCache[dayKey(for: now())] else { return nil }
        return (entry.matches, entry.fetchedAt)
    }

    private func performLoad(forceRefresh: Bool) async {
        // Start from a clean revalidation flag every load: only the revalidation
        // branch below re-raises it, so a load that was cancelled mid-revalidation
        // can't leave the footer spinner stuck on (the cancelled task returns early
        // without touching it; this next load clears it).
        isRevalidating = false
        // Captured once: the request below must be for the same day as `key`, even
        // if the selection moves while this load is suspended.
        let date = selectedDate
        let key = dayKey(for: date)

        // Warm, fresh cache and no force: hydrate synchronously — no network, no spinner.
        if !forceRefresh, let entry = dayCache[key], cacheIsFresh(entry, key: key) {
            present(entry.matches, forKey: key)
            return
        }

        // We will hit the network. Decide what to show meanwhile.
        if let entry = dayCache[key] {
            // We already have data for this day (today gone stale, or an explicit
            // refresh): keep showing it and revalidate quietly — never blank/flash.
            present(entry.matches, forKey: key)
            isRevalidating = true
        } else if loadedDayKey != key {
            // Cold day: clear the previous day's rows BEFORE the await so the new
            // header never sits above the old day's matches.
            allMatches = []
            availableCountries = []
            loadedDayKey = nil
            state = .loading
        } else {
            state = .loading
        }

        // Enrich with ISO codes/flags once per session. Non-fatal on failure.
        await ensureCountryIndex()
        if Task.isCancelled { return }

        do {
            let matches = try await service.fixtures(on: date, timezone: timezone)
            if Task.isCancelled { return }
            let fetchedAt = now()
            dayCache[key] = DayCache(matches: matches, fetchedAt: fetchedAt, fetchedDayKey: dayKey(for: fetchedAt))
            pruneDayCache(keeping: key)
            present(matches, forKey: key)
            isRevalidating = false
        } catch {
            if Task.isCancelled { return }
            isRevalidating = false
            if let entry = dayCache[key] {
                // A refresh failed but a good copy exists — keep showing it rather
                // than poisoning the cache or blanking the panel.
                present(entry.matches, forKey: key)
            } else {
                allMatches = []
                availableCountries = []
                loadedDayKey = nil
                state = .failed((error as? APIError)?.errorDescription ?? error.localizedDescription)
            }
        }
    }

    /// Drop cached days the pager can no longer reach (outside `pagingRange` from
    /// today), except the one just stored. Each entry holds every fixture worldwide
    /// for its day, and the menu-bar app runs for weeks without relaunching.
    private func pruneDayCache(keeping key: String) {
        guard let oldest = dayFromToday(offset: Self.pagingRange.lowerBound),
              let newest = dayFromToday(offset: Self.pagingRange.upperBound) else { return }
        let reachable = dayKey(for: oldest)...dayKey(for: newest)
        dayCache = dayCache.filter { $0.key == key || reachable.contains($0.key) }
    }

    /// Push a day's matches into the rendered state and rebuild derived data.
    private func present(_ matches: [Match], forKey key: String) {
        allMatches = matches
        rebuildCountries()
        reconcileSelection()
        loadedDayKey = key
        state = .loaded
    }

    /// Loads the country directory at most once per session, sharing a single
    /// in-flight request across concurrent loads. A failed attempt clears the
    /// cache so a later load can retry enrichment.
    private func ensureCountryIndex() async {
        guard countryIndex.isEmpty else { return }
        if let existing = countriesTask {
            countryIndex = await existing.value
            return
        }
        let task = Task { () -> [String: Country] in
            guard let directory = try? await service.countries() else { return [:] }
            return Dictionary(
                directory.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first }
            )
        }
        countriesTask = task
        let result = await task.value
        countryIndex = result
        if result.isEmpty { countriesTask = nil }   // allow a later retry
    }

    private func rebuildCountries() {
        var counts: [String: Int] = [:]
        for match in visibleMatches {
            counts[match.league.country, default: 0] += 1
        }
        availableCountries = counts.keys
            .map { name in
                Country(name: name, code: countryIndex[name]?.code)
            }
            .sorted { lhs, rhs in
                let cl = counts[lhs.name] ?? 0
                let cr = counts[rhs.name] ?? 0
                if cl != cr { return cl > cr }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    /// Re-applies the selection rule against already-loaded fixtures — used when the
    /// favorites change, so no new network fetch is needed.
    public func applyFavorites() {
        guard state == .loaded else { return }
        reconcileSelection()
    }

    /// Re-projects the cached matches after a visibility toggle (hide friendlies) —
    /// the country list itself can change, so rebuild it, then re-select. No fetch.
    public func applyFilters() {
        guard state == .loaded else { return }
        rebuildCountries()
        reconcileSelection()
    }

    /// Keep the current selection while its country still has fixtures — a refresh,
    /// a day change, or a favorites change must not move the user off the country
    /// they are reading. With no valid selection, land on the busiest favorite that
    /// has fixtures, else the busiest country.
    private func reconcileSelection() {
        if let current = selectedCountry,
           let refreshed = availableCountries.first(where: { $0.name == current.name }) {
            // Refresh the code in case the directory loaded after first paint.
            if selectedCountry != refreshed { selectedCountry = refreshed }
            return
        }
        selectedCountry = availableCountries.first(where: { favoriteCountryNames.contains($0.name) })
            ?? availableCountries.first
    }
}

/// The key sections are grouped by: one competition + round (so the same league id
/// under different rounds becomes distinct sections, and noisy logo/season fields
/// don't over-split a single round).
private struct LeagueGroupKey: Hashable {
    let id: Int
    let round: String?
}

/// A league plus its fixtures for the selected day.
public struct LeagueSection: Identifiable, Hashable, Sendable {
    public var league: League
    public var matches: [Match]
    /// Unique per competition + round — must not be `league.id` alone, or sections
    /// that share a league id (e.g. World Cup groups) collide in SwiftUI's `ForEach`.
    public var id: String { "\(league.id)#\(league.round ?? "")" }
}

/// A favorite country and its (capped) matches for the menu-bar panel.
public struct CountryMatches: Identifiable, Hashable, Sendable {
    public var country: Country
    public var matches: [Match]
    public var id: String { country.name }
}
