@testable import LeikdagurCore
import Foundation
import Testing

/// A movable wall clock for time-dependent tests (cache freshness across a day
/// rollover). Thread-safe so the view model may read it from any executor.
private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Date
    init(_ date: Date) { stored = date }
    var date: Date {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); defer { lock.unlock() }; stored = newValue }
    }
}

/// Covers the menu-bar day-pager: the per-day fixtures cache (so paging back to a
/// visited day spends no request), the ±7 clamp, today/relative-day derivations,
/// and the cache-preserving error handling.
@MainActor
@Suite("FixturesViewModel day paging")
struct FixturesPagingTests {
    private let utc = TimeZone(identifier: "UTC")!

    private func utcCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        return cal
    }

    /// `DayKey` for `offset` whole days from real today, in UTC.
    private func dayKey(_ offset: Int) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let date = cal.date(byAdding: .day, value: offset, to: Date())!
        return DayKey.string(for: date, timezone: utc)
    }

    /// A UTC-pinned model whose service returns `perDay[offset]` for each day
    /// (offsets relative to today); a missing offset yields an empty day.
    private func makeModel(perDay: [Int: [Match]] = [:]) -> (FixturesViewModel, MockFootballService) {
        let service = MockFootballService()
        service.countriesToReturn = SampleData.countries
        var map: [String: [Match]] = [:]
        for (offset, matches) in perDay { map[dayKey(offset)] = matches }
        service.fixturesByDateKey = map
        let viewModel = FixturesViewModel(service: service, timezone: utc)
        return (viewModel, service)
    }

    @Test func reloadingTheSameFreshDayServesFromCache() async {
        let (viewModel, service) = makeModel(perDay: [0: SampleData.matches])
        await viewModel.load()
        await viewModel.load()                 // same fresh day → cache hit
        #expect(service.fixturesCallCount == 1)
        #expect(viewModel.allMatches.count == 6)
    }

    @Test func forceRefreshBypassesTheCache() async {
        let (viewModel, service) = makeModel(perDay: [0: SampleData.matches])
        await viewModel.load()
        await viewModel.load(forceRefresh: true)
        #expect(service.fixturesCallCount == 2)
        #expect(service.countriesCallCount == 1)   // directory still fetched once
    }

    @Test func pagingFetchesANewDayThenCachesBothDirections() async {
        let (viewModel, service) = makeModel(perDay: [0: SampleData.matches, 1: [SampleData.matches[0]]])
        await viewModel.load()                 // today: fetch #1
        await viewModel.step(1)                // tomorrow: fetch #2
        #expect(viewModel.dayOffsetFromToday == 1)
        #expect(viewModel.allMatches.count == 1)
        await viewModel.step(-1)               // back to today: cache hit
        #expect(viewModel.isShowingToday)
        #expect(viewModel.allMatches.count == 6)
        await viewModel.step(1)                // tomorrow again: cache hit (future immutable)
        #expect(service.fixturesCallCount == 2)
        #expect(service.requestedDateKeys == [dayKey(0), dayKey(1)])
    }

    @Test func stepClampsToThePagingRange() async {
        let (viewModel, _) = makeModel()
        await viewModel.load()
        await viewModel.step(-100)
        #expect(viewModel.dayOffsetFromToday == FixturesViewModel.pagingRange.lowerBound)   // -7
        #expect(viewModel.canStepBackward == false)
        #expect(viewModel.canStepForward == true)
        await viewModel.step(100)
        #expect(viewModel.dayOffsetFromToday == FixturesViewModel.pagingRange.upperBound)   // +7
        #expect(viewModel.canStepForward == false)
    }

    @Test func goToTodayReturnsHome() async {
        let (viewModel, _) = makeModel()
        await viewModel.load()
        await viewModel.step(3)
        #expect(viewModel.isShowingToday == false)
        await viewModel.goToToday()
        #expect(viewModel.isShowingToday)
        #expect(viewModel.dayOffsetFromToday == 0)
    }

    @Test func isContentForSelectedDayTracksTheLoadedDay() async {
        let (viewModel, _) = makeModel(perDay: [0: SampleData.matches, 1: []])
        await viewModel.load()
        #expect(viewModel.isContentForSelectedDay)
        await viewModel.step(1)
        #expect(viewModel.isContentForSelectedDay)
    }

    @Test func aFailedRefreshKeepsTheCachedDay() async {
        let (viewModel, service) = makeModel(perDay: [0: SampleData.matches])
        await viewModel.load()                      // today cached
        service.fixturesError = .rateLimited(message: "slow down")
        await viewModel.load(forceRefresh: true)    // refresh fails
        #expect(viewModel.state == .loaded)         // not knocked to .failed
        #expect(viewModel.allMatches.count == 6)    // cached copy preserved
    }

    @Test func aColdFailureSurfacesTheError() async {
        let (viewModel, service) = makeModel()
        service.fixturesError = .rateLimited(message: "slow down")
        await viewModel.load()
        #expect(viewModel.state == .failed("slow down"))
        #expect(viewModel.allMatches.isEmpty)
    }

    /// A future day cached before kickoff (no scores) must NOT be served forever
    /// once it rolls into the past — it has to refetch to pick up the final result.
    @Test func aFutureDayCachedPreKickoffRefetchesOnceItBecomesPast() async {
        let cal = utcCalendar()
        let dayD = cal.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 12))!
        let dPlus1 = cal.date(byAdding: .day, value: 1, to: dayD)!
        let clock = Clock(dayD)

        let service = MockFootballService()
        service.countriesToReturn = SampleData.countries
        service.fixturesByDateKey = [
            DayKey.string(for: dayD, timezone: utc): [],
            DayKey.string(for: dPlus1, timezone: utc): SampleData.matches,
        ]
        let viewModel = FixturesViewModel(service: service, timezone: utc, date: dayD, now: { clock.date })

        await viewModel.load()                 // today = D
        await viewModel.step(1)                // D+1 (future): fetched pre-kickoff
        #expect(service.fixturesCallCount == 2)
        #expect(viewModel.allMatches.count == 6)

        // Still day D: re-viewing the cached future day is free.
        await viewModel.step(-1)               // back to D (today, fresh)
        await viewModel.step(1)                // D+1 again — future, cached
        #expect(service.fixturesCallCount == 2)

        // Two days pass; the still-selected D+1 is now "yesterday".
        clock.date = cal.date(byAdding: .day, value: 2, to: dayD)!
        #expect(viewModel.dayOffsetFromToday == -1)
        await viewModel.load()                 // re-evaluate: the pre-kickoff snapshot is now stale
        #expect(service.fixturesCallCount == 3)
        #expect(service.requestedDateKeys.last == DayKey.string(for: dPlus1, timezone: utc))
    }

    /// Cancelling a today revalidation mid-flight must not leave the footer
    /// "updating…" spinner stuck on once we land on a different day.
    @Test func aCancelledRevalidationDoesNotLeaveTheSpinnerStuck() async {
        let (viewModel, service) = makeModel(perDay: [0: SampleData.matches, 1: [SampleData.matches[0]]])
        await viewModel.load()                 // today cached

        let gate = Gate()
        service.fixturesGate = { await gate.wait() }

        // A forced revalidation parks inside fixtures() with isRevalidating == true.
        let reval = Task { await viewModel.load(forceRefresh: true) }
        for _ in 0..<1000 where !viewModel.isRevalidating { await Task.yield() }
        #expect(viewModel.isRevalidating)

        // Page to a fresh cold day — this cancels the parked revalidation.
        service.fixturesGate = nil
        await viewModel.step(1)
        #expect(viewModel.isRevalidating == false)
        #expect(viewModel.dayOffsetFromToday == 1)

        await gate.open()                      // let the cancelled fetch unwind
        _ = await reval.value
        #expect(viewModel.isRevalidating == false)
    }
}
