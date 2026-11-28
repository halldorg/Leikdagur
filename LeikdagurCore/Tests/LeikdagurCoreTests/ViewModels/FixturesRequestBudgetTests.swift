@testable import LeikdagurCore
import Foundation
import Testing

/// A movable wall clock. Thread-safe so the view model may read it from any executor.
private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Date
    init(_ date: Date) { stored = date }
    var date: Date {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); defer { lock.unlock() }; stored = newValue }
    }
}

/// Covers the rules that decide whether `FixturesViewModel` spends a request:
/// overlapping loads, the per-fixture detail cache, and day-cache eviction.
@MainActor
@Suite("FixturesViewModel request budget")
struct FixturesRequestBudgetTests {
    private let utc = TimeZone(identifier: "UTC")!
    private let noon = Date(timeIntervalSince1970: 1_781_697_600)   // 2026-06-17 12:00 UTC

    private func makeModel(
        matches: [Match] = SampleData.matches
    ) -> (FixturesViewModel, MockFootballService, Clock) {
        let service = MockFootballService()
        service.countriesToReturn = SampleData.countries
        service.fixturesToReturn = matches
        let clock = Clock(noon)
        let viewModel = FixturesViewModel(service: service, timezone: utc, date: noon, now: { clock.date })
        return (viewModel, service, clock)
    }

    // MARK: Overlapping loads

    /// Two triggers for the same day (a deep link plus the view's reload task, a
    /// saved key plus the onboarding task) must share one request, not cancel the
    /// first mid-flight and issue it again.
    @Test func overlappingLoadsOfTheSameDayShareOneRequest() async {
        let (viewModel, service, _) = makeModel()
        await viewModel.load()                               // today + directory: fetch #1
        let gate = Gate()
        service.fixturesGate = { await gate.wait() }

        let first = Task { await viewModel.step(1) }         // tomorrow: fetch #2, parked
        for _ in 0..<1000 where service.fixturesCallCount < 2 { await Task.yield() }
        let second = Task { await viewModel.load() }         // same day again
        for _ in 0..<50 { await Task.yield() }

        await gate.open()
        _ = await (first.value, second.value)
        #expect(service.fixturesCallCount == 2)
        #expect(viewModel.state == .loaded)
        #expect(viewModel.isContentForSelectedDay)
    }

    @Test func aLoadForAnotherDayStillReplacesTheOneInFlight() async {
        let (viewModel, service, _) = makeModel()
        await viewModel.load()
        let gate = Gate()
        service.fixturesGate = { await gate.wait() }

        let first = Task { await viewModel.step(1) }
        for _ in 0..<1000 where service.fixturesCallCount < 2 { await Task.yield() }
        service.fixturesGate = nil
        await viewModel.step(1)                              // on to the day after
        await gate.open()
        _ = await first.value

        #expect(viewModel.dayOffsetFromToday == 2)
        #expect(viewModel.isContentForSelectedDay)
        #expect(service.fixturesCallCount == 3)
    }

    // MARK: Shared cache

    /// The macOS menu-bar panel and browser window are two view models over the
    /// same data: what one has fetched, the other must not request again.
    @Test func viewModelsSharingACacheFetchADayOnce() async throws {
        let service = MockFootballService()
        service.countriesToReturn = SampleData.countries
        service.fixturesToReturn = [makeMatch(id: 8, short: "FT")]
        let clock = Clock(noon)
        let cache = FixturesCache()
        let panel = FixturesViewModel(service: service, timezone: utc, date: noon, cache: cache, now: { clock.date })
        let browser = FixturesViewModel(service: service, timezone: utc, date: noon, cache: cache, now: { clock.date })

        await panel.load()
        await browser.load()
        #expect(service.fixturesCallCount == 1)
        #expect(service.countriesCallCount == 1)
        #expect(browser.allMatches.map(\.id) == [8])
        #expect(browser.availableCountries.first?.code == "GB")   // directory shared too

        _ = try await panel.loadDetail(id: 8)
        _ = try await browser.loadDetail(id: 8)
        #expect(service.fixtureDetailCallCount == 1)
    }

    @Test func viewModelsWithTheirOwnCachesFetchSeparately() async {
        let (first, service, _) = makeModel()
        let second = FixturesViewModel(service: service, timezone: utc, date: noon)
        await first.load()
        await second.load()
        #expect(service.fixturesCallCount == 2)
    }

    // MARK: Selection

    @Test func aRefreshKeepsTheCountryTheUserSelected() async {
        let (viewModel, _, _) = makeModel()
        viewModel.favoriteCountryNames = ["Iceland"]
        await viewModel.load()
        #expect(viewModel.selectedCountry?.name == "Iceland")   // first paint: the favorite

        viewModel.selectedCountry = viewModel.availableCountries.first { $0.name == "Spain" }
        await viewModel.load(forceRefresh: true)
        #expect(viewModel.selectedCountry?.name == "Spain")     // not snapped back
        viewModel.favoriteCountryNames = ["Iceland", "England"]
        viewModel.applyFavorites()
        #expect(viewModel.selectedCountry?.name == "Spain")
    }

    @Test func aSelectionWithNoFixturesFallsBackToTheFavorite() async {
        let (viewModel, service, _) = makeModel()
        viewModel.favoriteCountryNames = ["Iceland"]
        await viewModel.load()
        viewModel.selectedCountry = viewModel.availableCountries.first { $0.name == "Spain" }

        service.fixturesToReturn = SampleData.matches.filter { $0.league.country != "Spain" }
        await viewModel.load(forceRefresh: true)
        #expect(viewModel.selectedCountry?.name == "Iceland")
    }

    // MARK: Detail cache

    @Test func aLiveFixturesDetailIsRefetchedAfterItsFreshnessWindow() async throws {
        let (viewModel, service, clock) = makeModel(matches: [makeMatch(id: 7, short: "1H")])
        await viewModel.load()

        _ = try await viewModel.loadDetail(id: 7)
        clock.date = noon.addingTimeInterval(30)
        _ = try await viewModel.loadDetail(id: 7)            // re-opened at once: cached
        #expect(service.fixtureDetailCallCount == 1)

        clock.date = noon.addingTimeInterval(20 * 60)
        _ = try await viewModel.loadDetail(id: 7)            // 20 minutes of football later
        #expect(service.fixtureDetailCallCount == 2)
    }

    @Test func aFinishedFixturesDetailIsCachedForTheSession() async throws {
        let (viewModel, service, clock) = makeModel(matches: [makeMatch(id: 8, short: "FT")])
        await viewModel.load()

        _ = try await viewModel.loadDetail(id: 8)
        clock.date = noon.addingTimeInterval(3 * 3600)
        _ = try await viewModel.loadDetail(id: 8)
        #expect(service.fixtureDetailCallCount == 1)
    }

    @Test func aFailedDetailRefetchFallsBackToTheCopyAlreadyHeld() async throws {
        let (viewModel, service, clock) = makeModel(matches: [makeMatch(id: 7, short: "1H")])
        service.detailToReturn = MatchDetail(statistics: [TeamMatchStats(id: 1, teamName: "X", items: [])])
        await viewModel.load()
        _ = try await viewModel.loadDetail(id: 7)

        clock.date = noon.addingTimeInterval(20 * 60)
        service.detailError = .rateLimited(message: "slow down")
        let detail = try await viewModel.loadDetail(id: 7)
        #expect(detail.statistics.count == 1)
        #expect(service.fixtureDetailCallCount == 2)
    }

    // MARK: Day-cache eviction

    /// A settled past day is normally served from cache forever. Once it is further
    /// back than the pager reaches it is dropped, so a long-running session doesn't
    /// accumulate every day it has ever shown.
    @Test func daysBeyondThePagingRangeAreEvicted() async {
        let (viewModel, service, clock) = makeModel()
        await viewModel.load()                               // D: fetch #1
        await viewModel.step(-1)                             // D-1, settled: fetch #2
        await viewModel.step(1)                              // back to D: cached
        await viewModel.step(-1)                             // D-1 again: cached
        #expect(service.fixturesCallCount == 2)
        let dayBefore = viewModel.selectedDate

        clock.date = noon.addingTimeInterval(10 * 86_400)
        await viewModel.goToToday()                          // D+10: fetch #3, evicts D-1 and D
        #expect(service.fixturesCallCount == 3)

        viewModel.selectedDate = dayBefore
        await viewModel.load()                               // D-1 is gone: fetch #4
        #expect(service.fixturesCallCount == 4)
    }
}
