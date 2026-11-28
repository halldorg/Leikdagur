import Foundation
import Observation

/// Drives the watch's single screen: today's favorite fixtures split into what's
/// live, what's next, and what's finished. Deliberately much smaller than
/// `FixturesViewModel` — no country directory, no day paging, no sectioning —
/// because the watch only ever asks "what's happening right now?".
@MainActor
@Observable
public final class LiveBoardViewModel {
    public enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    // Inputs (fed by the WatchConnectivity sync).
    public var favoriteCountryNames: Set<String> = []
    public var hideFriendlies: Bool = true

    // Outputs
    public private(set) var state: LoadState = .idle
    public private(set) var fetchedAt: Date?
    /// True while a fetch is on the wire — the refresh button reads this so a second
    /// tap can't line up a second request behind the first.
    public private(set) var isRefreshing = false
    /// Favorite fixtures whose scoreline changed on the last refresh — the view
    /// plays a haptic per refresh when this is non-empty.
    public private(set) var goalEvents: [Match] = []

    public let timezone: TimeZone
    private let service: FootballService
    /// Wall clock, injected so freshness/bucketing logic is testable.
    private let now: () -> Date
    private var allMatches: [Match] = []
    /// Serialises overlapping loads so a single trigger can't double-fetch.
    private var loadTask: Task<Void, Never>?

    /// How long a fetch stays fresh before the next `load()` actually hits the API.
    /// Fetches only ever happen at the user's request (open/refresh/shake); this
    /// just keeps an accidental double-trigger from spending two requests.
    private static let liveTTL: TimeInterval = 60
    /// How old the board must be before bringing the app to the front reloads it.
    private static let activationInterval: TimeInterval = 5 * 60
    /// How long past its kickoff a fixture still marked "scheduled" counts as due.
    /// Beyond this the provider simply isn't covering it live, and reloading on
    /// every wrist raise would wait for an update that is not coming.
    private static let dueWindow: TimeInterval = 3 * 3600

    public init(
        service: FootballService,
        timezone: TimeZone = .current,
        favoriteCountryNames: Set<String> = [],
        hideFriendlies: Bool = true,
        now: @escaping () -> Date = { Date() }
    ) {
        self.service = service
        self.timezone = timezone
        self.favoriteCountryNames = favoriteCountryNames
        self.hideFriendlies = hideFriendlies
        self.now = now
    }

    // MARK: - Derived

    /// Today's fixtures narrowed to the favorites scope (same rules as the widgets).
    private var pool: [Match] {
        allMatches.filter {
            (!hideFriendlies || !$0.league.isFriendly) && favoriteCountryNames.contains($0.league.country)
        }
    }

    /// In-progress games (incl. halftime), earliest kickoff first.
    public var live: [Match] {
        pool.filter { $0.status.isLive }.sorted { $0.kickoff < $1.kickoff }
    }

    /// Genuinely upcoming games (scheduled phase only — a postponed fixture keeps
    /// its original kickoff and must never masquerade as next), soonest first.
    public var upNext: [Match] {
        let reference = now()
        return pool
            .filter { $0.status.phase == .scheduled && $0.kickoff >= reference }
            .sorted { $0.kickoff < $1.kickoff }
    }

    /// Everything the other buckets don't claim — finals, but also postponed,
    /// suspended, cancelled, and past-kickoff oddities — most recent first. A
    /// complement (not a phase whitelist) so no fixture the API returns can fall
    /// between the buckets and leave the board blank.
    public var earlier: [Match] {
        let upcomingIDs = Set(upNext.map(\.id))
        return pool
            .filter { !$0.status.isLive && !upcomingIDs.contains($0.id) }
            .sorted { $0.kickoff > $1.kickoff }
    }

    /// Whether the board has anything at all to show for today.
    public var isEmpty: Bool { pool.isEmpty }

    // MARK: - Loading

    public func load(forceRefresh: Bool = false) async {
        if let task = loadTask {
            // A fetch already on the wire is as fresh as a forced one would be: join
            // it rather than spend a second request right behind it.
            let joinedFetch = isRefreshing
            await task.value
            if !forceRefresh || joinedFetch { return }
        }
        let task = Task { await performLoad(forceRefresh: forceRefresh) }
        loadTask = task
        await task.value
        // Only clear our own registration — a force-refresh that interleaved with
        // us may have installed a newer task that is still in flight.
        if loadTask == task { loadTask = nil }
    }

    /// Whether bringing the app to the front (a launch, or a wrist raise with the
    /// app showing) is worth a request. The first board of the day always is. After
    /// that only when something can have changed — a favorite is in play, or due to
    /// have kicked off — and the board is at least `activationInterval` old, and
    /// never on a red budget. The refresh button and a shake bypass all of this.
    public func shouldLoadOnActivation(band: BudgetBand?) -> Bool {
        let reference = now()
        let hasToday = state == .loaded && fetchedAt.map {
            DayKey.string(for: $0, timezone: timezone) == DayKey.string(for: reference, timezone: timezone)
        } == true
        guard hasToday, let fetchedAt else {
            // Nothing for today yet. Don't hammer a quota that has already refused us.
            if case .failed = state, band == .red { return false }
            return true
        }
        if band == .red { return false }
        if reference.timeIntervalSince(fetchedAt) < Self.activationInterval { return false }
        return pool.contains { match in
            if match.status.isLive { return true }
            let sinceKickoff = reference.timeIntervalSince(match.kickoff)
            return match.status.phase == .scheduled && sinceKickoff >= 0 && sinceKickoff < Self.dueWindow
        }
    }

    /// `load()`, but only when `shouldLoadOnActivation` says it is worth a request.
    public func loadOnActivation(band: BudgetBand?) async {
        guard shouldLoadOnActivation(band: band) else { return }
        await load()
    }

    private func performLoad(forceRefresh: Bool) async {
        let reference = now()
        // Fresh enough (same day, within TTL) → serve what we have, spend nothing.
        if !forceRefresh, state == .loaded, let fetchedAt,
           reference.timeIntervalSince(fetchedAt) < Self.liveTTL,
           DayKey.string(for: fetchedAt, timezone: timezone) == DayKey.string(for: reference, timezone: timezone) {
            return
        }
        if allMatches.isEmpty { state = .loading }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let fetched = try await service.fixtures(on: reference, timezone: timezone)
            let changed = Self.scoreChanges(from: allMatches, to: fetched)
            allMatches = fetched
            // Report goals only for fixtures the board actually shows.
            let visibleIDs = Set(pool.map(\.id))
            goalEvents = changed.filter { visibleIDs.contains($0.id) }
            fetchedAt = reference
            state = .loaded
        } catch {
            goalEvents = []
            // A same-day refresh failure keeps showing the stale board. But once
            // the day has rolled over, yesterday's fixtures — including games that
            // were "live" at 23:50 — must not pass as today's: clear instead.
            let sameDay = fetchedAt.map {
                DayKey.string(for: $0, timezone: timezone) == DayKey.string(for: reference, timezone: timezone)
            } ?? false
            if allMatches.isEmpty || !sameDay {
                allMatches = []
                fetchedAt = nil
                state = .failed(error.localizedDescription)
            }
        }
    }

    /// Fixtures (by id) whose goal total *increased* between two fetches — the
    /// goal detector behind the watch's haptic. Comparing totals (nil as 0) means
    /// the kickoff transition from nil goals to a 0–0 scoreline is not a "goal",
    /// and a VAR-disallowed goal doesn't buzz either. Pure and order-independent.
    public static func scoreChanges(from old: [Match], to new: [Match]) -> [Match] {
        guard !old.isEmpty else { return [] }
        var oldByID: [Int: Match] = [:]
        for match in old { oldByID[match.id] = match }
        return new.filter { match in
            guard let previous = oldByID[match.id] else { return false }
            let total = (match.homeGoals ?? 0) + (match.awayGoals ?? 0)
            let previousTotal = (previous.homeGoals ?? 0) + (previous.awayGoals ?? 0)
            return total > previousTotal
        }
    }

    // MARK: - Complications

    /// The last successful fetch packaged for `SharedDayStore.write`, so the
    /// complications render exactly what the board shows without fetching.
    public func snapshotForComplications() -> WidgetSnapshot? {
        guard let fetchedAt, state == .loaded else { return nil }
        return .scoped(
            dayKey: DayKey.string(for: fetchedAt, timezone: timezone),
            fetchedAt: fetchedAt,
            from: allMatches,
            favoriteCountries: favoriteCountryNames,
            hideFriendlies: hideFriendlies
        )
    }
}
