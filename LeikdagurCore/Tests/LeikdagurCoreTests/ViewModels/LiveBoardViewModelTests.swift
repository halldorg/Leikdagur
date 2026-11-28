@testable import LeikdagurCore
import Foundation
import Testing

/// A movable wall clock for time-dependent tests (day rollover). Thread-safe so
/// the view model may read it from any executor.
private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Date
    init(_ date: Date) { stored = date }
    var date: Date {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); defer { lock.unlock() }; stored = newValue }
    }
}

@MainActor
@Suite("LiveBoardViewModel")
struct LiveBoardViewModelTests {
    private let now = Date(timeIntervalSince1970: 1000)

    private func makeModel(
        service: MockFootballService,
        favorites: Set<String> = ["England"],
        hideFriendlies: Bool = true
    ) -> LiveBoardViewModel {
        LiveBoardViewModel(service: service,
                           timezone: TimeZone(identifier: "UTC")!,
                           favoriteCountryNames: favorites,
                           hideFriendlies: hideFriendlies,
                           now: { self.now })
    }

    // MARK: Scope

    @Test func scopesToFavoritesAndDropsFriendlies() async {
        let service = MockFootballService()
        service.fixturesToReturn = [
            makeMatch(id: 1, country: "England", kickoff: 900, short: "1H"),
            makeMatch(id: 2, country: "Spain", kickoff: 900, short: "1H"),          // not a favorite
            makeMatch(id: 3, leagueName: "Club Friendlies", country: "England",     // friendly
                      kickoff: 950, short: "1H"),
        ]
        let model = makeModel(service: service)
        await model.load()
        #expect(model.live.map(\.id) == [1])
    }

    @Test func showsFriendliesWhenHideIsOff() async {
        let service = MockFootballService()
        service.fixturesToReturn = [
            makeMatch(id: 1, leagueName: "Club Friendlies", country: "England", kickoff: 900, short: "1H"),
        ]
        let model = makeModel(service: service, hideFriendlies: false)
        await model.load()
        #expect(model.live.map(\.id) == [1])
    }

    // MARK: Bucketing

    @Test func bucketsLiveUpNextAndFinished() async {
        let service = MockFootballService()
        service.fixturesToReturn = [
            makeMatch(id: 1, country: "England", kickoff: 100, short: "FT"),
            makeMatch(id: 2, country: "England", kickoff: 800, short: "FT"),
            makeMatch(id: 3, country: "England", kickoff: 950, short: "HT"),
            makeMatch(id: 4, country: "England", kickoff: 900, short: "1H"),
            makeMatch(id: 5, country: "England", kickoff: 2000, short: "NS"),
            makeMatch(id: 6, country: "England", kickoff: 1500, short: "NS"),
        ]
        let model = makeModel(service: service)
        await model.load()
        #expect(model.live.map(\.id) == [4, 3])          // kickoff order
        #expect(model.upNext.map(\.id) == [6, 5])        // soonest first
        #expect(model.earlier.map(\.id) == [2, 1])       // most recent first
        #expect(!model.isEmpty)
    }

    @Test func postponedOrCancelledNeverAppearInUpNextButStillShow() async {
        let service = MockFootballService()
        service.fixturesToReturn = [
            makeMatch(id: 1, country: "England", kickoff: 1200, short: "PST"),
            makeMatch(id: 2, country: "England", kickoff: 1300, short: "CANC"),
            makeMatch(id: 3, country: "England", kickoff: 1500, short: "NS"),
        ]
        let model = makeModel(service: service)
        await model.load()
        #expect(model.upNext.map(\.id) == [3])
        // ...but they land in `earlier`, not between the buckets.
        #expect(Set(model.earlier.map(\.id)) == [1, 2])
    }

    @Test func noFixtureFallsBetweenTheBuckets() async {
        // SUSP, past-kickoff NS, and an unknown code must all land somewhere.
        let service = MockFootballService()
        service.fixturesToReturn = [
            makeMatch(id: 1, country: "England", kickoff: 500, short: "SUSP"),
            makeMatch(id: 2, country: "England", kickoff: 400, short: "NS"),    // kickoff passed
            makeMatch(id: 3, country: "England", kickoff: 300, short: "WEIRD"),
        ]
        let model = makeModel(service: service)
        await model.load()
        #expect(Set(model.live.map(\.id) + model.upNext.map(\.id) + model.earlier.map(\.id)) == [1, 2, 3])
        #expect(!model.isEmpty)
    }

    // MARK: Freshness

    @Test func reloadWithinTTLSpendsNoRequest() async {
        let service = MockFootballService()
        service.fixturesToReturn = [makeMatch(id: 1, country: "England", kickoff: 2000)]
        let model = makeModel(service: service)
        await model.load()
        await model.load()
        #expect(service.fixturesCallCount == 1)
    }

    @Test func forceRefreshAlwaysFetches() async {
        let service = MockFootballService()
        let model = makeModel(service: service)
        await model.load()
        await model.load(forceRefresh: true)
        #expect(service.fixturesCallCount == 2)
    }

    /// A double-tap on refresh (or a shake landing mid-refresh) must not line up a
    /// second request behind the one already on the wire.
    @Test func aSecondRefreshJoinsTheOneAlreadyOnTheWire() async {
        let service = MockFootballService()
        let gate = Gate()
        service.fixturesGate = { await gate.wait() }
        let model = makeModel(service: service)

        let first = Task { await model.load(forceRefresh: true) }
        for _ in 0..<1000 where !model.isRefreshing { await Task.yield() }
        #expect(model.isRefreshing)
        let second = Task { await model.load(forceRefresh: true) }
        for _ in 0..<50 { await Task.yield() }

        await gate.open()
        _ = await (first.value, second.value)
        #expect(service.fixturesCallCount == 1)
        #expect(model.isRefreshing == false)
    }

    @Test func failedRefreshKeepsTheStaleBoard() async {
        let service = MockFootballService()
        service.fixturesToReturn = [makeMatch(id: 1, country: "England", kickoff: 900, short: "1H")]
        let model = makeModel(service: service)
        await model.load()
        service.fixturesError = .rateLimited(message: nil)
        await model.load(forceRefresh: true)
        #expect(model.state == .loaded)
        #expect(model.live.map(\.id) == [1])
    }

    @Test func failedRefreshAfterDayRolloverClearsYesterdaysBoard() async {
        let service = MockFootballService()
        service.fixturesToReturn = [makeMatch(id: 1, country: "England", kickoff: 900, short: "2H")]
        let clock = Clock(now)
        let model = LiveBoardViewModel(service: service,
                                       timezone: TimeZone(identifier: "UTC")!,
                                       favoriteCountryNames: ["England"],
                                       now: { clock.date })
        await model.load()
        #expect(model.live.map(\.id) == [1])

        // Midnight passes and the next fetch fails: yesterday's "live" game must
        // not be presented as today's board.
        clock.date = now.addingTimeInterval(86_400)
        service.fixturesError = .transport("offline")
        await model.load(forceRefresh: true)
        #expect(model.isEmpty)
        guard case .failed = model.state else {
            Issue.record("expected .failed, got \(model.state)")
            return
        }
    }

    @Test func failureWithNothingToShowSurfacesTheError() async {
        let service = MockFootballService()
        service.fixturesError = .missingAPIKey
        let model = makeModel(service: service)
        await model.load()
        guard case .failed = model.state else {
            Issue.record("expected .failed, got \(model.state)")
            return
        }
    }

    // MARK: Loading on activation

    private func clockedModel(_ service: MockFootballService, clock: Clock) -> LiveBoardViewModel {
        LiveBoardViewModel(service: service,
                           timezone: TimeZone(identifier: "UTC")!,
                           favoriteCountryNames: ["England"],
                           now: { clock.date })
    }

    @Test func theFirstBoardOfTheDayAlwaysLoads() {
        let model = makeModel(service: MockFootballService())
        #expect(model.shouldLoadOnActivation(band: nil))
        #expect(model.shouldLoadOnActivation(band: .red))
    }

    /// Nothing in play and nothing due: no request could show anything new, so a
    /// wrist raise must not spend one — however old the board is.
    @Test func aQuietBoardIsNotReloadedOnActivation() async {
        let service = MockFootballService()
        service.fixturesToReturn = [
            makeMatch(id: 1, country: "England", kickoff: 100, short: "FT"),
            makeMatch(id: 2, country: "England", kickoff: 50_000, short: "NS"),
        ]
        let clock = Clock(now)
        let model = clockedModel(service, clock: clock)
        await model.load()

        clock.date = now.addingTimeInterval(3600)
        #expect(model.shouldLoadOnActivation(band: .green) == false)
        await model.loadOnActivation(band: .green)
        #expect(service.fixturesCallCount == 1)
    }

    @Test func aFavoriteInPlayIsReloadedOnceTheBoardHasAged() async {
        let service = MockFootballService()
        service.fixturesToReturn = [makeMatch(id: 1, country: "England", kickoff: 900, short: "2H")]
        let clock = Clock(now)
        let model = clockedModel(service, clock: clock)
        await model.load()

        clock.date = now.addingTimeInterval(120)             // raised again two minutes later
        #expect(model.shouldLoadOnActivation(band: .green) == false)

        clock.date = now.addingTimeInterval(6 * 60)
        #expect(model.shouldLoadOnActivation(band: .green))
        #expect(model.shouldLoadOnActivation(band: .red) == false)   // nearly out: leave it to the user
        await model.loadOnActivation(band: .green)
        #expect(service.fixturesCallCount == 2)
    }

    @Test func aFixtureDueToHaveKickedOffIsReloadedButNotChasedForHours() async {
        let service = MockFootballService()
        service.fixturesToReturn = [makeMatch(id: 1, country: "England", kickoff: 1200, short: "NS")]
        let clock = Clock(now)
        let model = clockedModel(service, clock: clock)
        await model.load()

        clock.date = now.addingTimeInterval(100)             // not kicked off yet
        #expect(model.shouldLoadOnActivation(band: nil) == false)
        clock.date = Date(timeIntervalSince1970: 1200 + 400) // kicked off, board 10 minutes old
        #expect(model.shouldLoadOnActivation(band: nil))
        clock.date = Date(timeIntervalSince1970: 1200 + 4 * 3600)   // still "NS": not covered live
        #expect(model.shouldLoadOnActivation(band: nil) == false)
    }

    @Test func aNewDayLoadsAgain() async {
        let service = MockFootballService()
        service.fixturesToReturn = [makeMatch(id: 1, country: "England", kickoff: 100, short: "FT")]
        let clock = Clock(now)
        let model = clockedModel(service, clock: clock)
        await model.load()
        clock.date = now.addingTimeInterval(86_400)
        #expect(model.shouldLoadOnActivation(band: .green))
    }

    @Test func aRefusedQuotaIsNotRetriedOnEveryActivation() async {
        let service = MockFootballService()
        service.fixturesError = .rateLimited(message: nil)
        let model = makeModel(service: service)
        await model.load()
        #expect(model.shouldLoadOnActivation(band: .red) == false)
        #expect(model.shouldLoadOnActivation(band: nil))      // an ordinary failure is retried
    }

    // MARK: Goal detection

    @Test func detectsScorelineChangesOnFavoritesOnly() async {
        let service = MockFootballService()
        service.fixturesToReturn = [
            makeMatch(id: 1, country: "England", kickoff: 900, short: "1H", homeGoals: 0, awayGoals: 0),
            makeMatch(id: 2, country: "Spain", kickoff: 900, short: "1H", homeGoals: 0, awayGoals: 0),
        ]
        let model = makeModel(service: service)
        await model.load()
        #expect(model.goalEvents.isEmpty)

        service.fixturesToReturn = [
            makeMatch(id: 1, country: "England", kickoff: 900, short: "1H", homeGoals: 1, awayGoals: 0),
            makeMatch(id: 2, country: "Spain", kickoff: 900, short: "1H", homeGoals: 2, awayGoals: 0),
        ]
        await model.load(forceRefresh: true)
        // Spain scored too, but it isn't a favorite — no haptic for it.
        #expect(model.goalEvents.map(\.id) == [1])
    }

    @Test func firstFetchNeverCountsAsAGoal() {
        let fresh = [makeMatch(id: 1, homeGoals: 3, awayGoals: 2)]
        #expect(LiveBoardViewModel.scoreChanges(from: [], to: fresh).isEmpty)
    }

    @Test func kickoffTransitionFromNilGoalsToNilNilIsNotAGoal() {
        // NS (nil goals) → 1H (0–0) is the match starting, not a goal.
        let before = [makeMatch(id: 1, short: "NS")]
        let after = [makeMatch(id: 1, short: "1H", homeGoals: 0, awayGoals: 0)]
        #expect(LiveBoardViewModel.scoreChanges(from: before, to: after).isEmpty)
    }

    @Test func disallowedGoalDoesNotBuzz() {
        // VAR takes a goal away — the total decreased, no haptic.
        let before = [makeMatch(id: 1, short: "1H", homeGoals: 1, awayGoals: 0)]
        let after = [makeMatch(id: 1, short: "1H", homeGoals: 0, awayGoals: 0)]
        #expect(LiveBoardViewModel.scoreChanges(from: before, to: after).isEmpty)
    }

    // MARK: Complications hand-off

    @Test func snapshotCarriesTheBoardScope() async {
        let service = MockFootballService()
        service.fixturesToReturn = [makeMatch(id: 1, country: "England", kickoff: 900, short: "1H")]
        let model = makeModel(service: service, favorites: ["England", "Iceland"], hideFriendlies: false)
        await model.load()
        let snapshot = model.snapshotForComplications()
        #expect(snapshot?.dayKey == DayKey.string(for: now, timezone: TimeZone(identifier: "UTC")!))
        #expect(snapshot?.matches.map(\.id) == [1])
        #expect(Set(snapshot?.favoriteCountries ?? []) == ["England", "Iceland"])
        #expect(snapshot?.hideFriendlies == false)
    }

    @Test func snapshotCarriesOnlyWhatTheComplicationCanRender() async {
        // The watch fetches every fixture worldwide; the complication draws one. Only
        // the in-scope matches belong in the file the extension has to decode.
        let service = MockFootballService()
        service.fixturesToReturn = [
            makeMatch(id: 1, country: "England", kickoff: 900, short: "1H"),
            makeMatch(id: 2, country: "Brazil", kickoff: 900, short: "1H"),
            makeMatch(id: 3, leagueName: "Club Friendlies", country: "England", kickoff: 900),
        ]
        let model = makeModel(service: service, favorites: ["England"], hideFriendlies: true)
        await model.load()
        #expect(model.snapshotForComplications()?.matches.map(\.id) == [1])
    }

    @Test func noSnapshotBeforeASuccessfulLoad() {
        let model = makeModel(service: MockFootballService())
        #expect(model.snapshotForComplications() == nil)
    }
}
