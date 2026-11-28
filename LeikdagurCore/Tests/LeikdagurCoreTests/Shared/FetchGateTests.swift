@testable import LeikdagurCore
import Foundation
import Testing

@Suite("FetchGate")
struct FetchGateTests {
    /// A movable, thread-safe clock for the gate's injected `now`.
    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: Date
        init(_ d: Date) { stored = d }
        var date: Date {
            get { lock.lock(); defer { lock.unlock() }; return stored }
            set { lock.lock(); stored = newValue; lock.unlock() }
        }
        func advance(_ seconds: TimeInterval) { date = date.addingTimeInterval(seconds) }
    }

    private func makeGate(minInterval: TimeInterval = 600, dailyCap: Int = 25, clock: Clock) -> FetchGate {
        FetchGate(config: .init(minInterval: minInterval, dailyCap: dailyCap),
                  store: InMemoryFetchLedgerStore(),
                  now: { clock.date })
    }

    @Test func foregroundIsAlwaysGranted() {
        let clock = Clock(Date(timeIntervalSince1970: 0))
        let gate = makeGate(clock: clock)
        for _ in 0..<50 { #expect(gate.tryAcquire(.foreground, dayKey: "D")) }
    }

    @Test func autonomousCallsAreSpacedByMinInterval() {
        let clock = Clock(Date(timeIntervalSince1970: 0))
        let gate = makeGate(minInterval: 600, clock: clock)
        #expect(gate.tryAcquire(.background, dayKey: "D"))
        #expect(gate.tryAcquire(.background, dayKey: "D") == false)   // too soon
        clock.advance(600)
        #expect(gate.tryAcquire(.widget, dayKey: "D"))                // spaced → granted
    }

    @Test func autonomousCallsAreCappedPerDay() {
        let clock = Clock(Date(timeIntervalSince1970: 0))
        let gate = makeGate(minInterval: 1, dailyCap: 3, clock: clock)
        var granted = 0
        for _ in 0..<10 {
            if gate.tryAcquire(.widget, dayKey: "D") { granted += 1 }
            clock.advance(2)
        }
        #expect(granted == 3)
    }

    @Test func redBandStopsAutonomousButNotForeground() {
        let clock = Clock(Date(timeIntervalSince1970: 0))
        let gate = makeGate(minInterval: 1, clock: clock)
        clock.advance(10)
        #expect(gate.tryAcquire(.background, dayKey: "D", band: .red) == false)
        #expect(gate.tryAcquire(.foreground, dayKey: "D", band: .red))   // user may still try
    }

    @Test func amberBandDoublesTheInterval() {
        let clock = Clock(Date(timeIntervalSince1970: 0))
        let gate = makeGate(minInterval: 600, clock: clock)
        #expect(gate.tryAcquire(.background, dayKey: "D", band: .amber))
        clock.advance(600)
        #expect(gate.tryAcquire(.background, dayKey: "D", band: .amber) == false)  // needs 1200 at amber
        clock.advance(600)
        #expect(gate.tryAcquire(.background, dayKey: "D", band: .amber))
    }

    @Test func dayRolloverResetsTheCap() {
        let clock = Clock(Date(timeIntervalSince1970: 0))
        let gate = makeGate(minInterval: 1, dailyCap: 2, clock: clock)
        clock.advance(2); #expect(gate.tryAcquire(.background, dayKey: "D1"))
        clock.advance(2); #expect(gate.tryAcquire(.background, dayKey: "D1"))
        clock.advance(2); #expect(gate.tryAcquire(.background, dayKey: "D1") == false)  // capped
        clock.advance(2); #expect(gate.tryAcquire(.background, dayKey: "D2"))           // new day → reset
    }

    @Test func releasedAutonomousSpendDoesNotConsumeTheDailyCap() {
        let clock = Clock(Date(timeIntervalSince1970: 0))
        let gate = makeGate(minInterval: 1, dailyCap: 2, clock: clock)
        // Five wakes that each acquire then roll back (e.g. no connectivity) must not
        // exhaust a cap of 2 — the budget is restored every time.
        for _ in 0..<5 {
            clock.advance(2)
            let outcome = gate.acquire(.background, dayKey: "D")
            #expect(outcome.granted)
            gate.releaseAutonomous(dayKey: "D", restoringLastFetchAt: outcome.priorLastFetchAt)
        }
        // The two real (kept) calls the cap allows still succeed afterwards.
        clock.advance(2); #expect(gate.tryAcquire(.background, dayKey: "D"))
        clock.advance(2); #expect(gate.tryAcquire(.background, dayKey: "D"))
        clock.advance(2); #expect(gate.tryAcquire(.background, dayKey: "D") == false)   // now capped
    }

    @Test func releasedAutonomousSpendRestoresSpacingForTheNextWake() {
        let clock = Clock(Date(timeIntervalSince1970: 0))
        let gate = makeGate(minInterval: 600, clock: clock)
        clock.advance(600)
        #expect(gate.tryAcquire(.background, dayKey: "D"))                 // kept; lastFetchAt = 600
        clock.advance(600)                                                // now 1200
        let outcome = gate.acquire(.background, dayKey: "D")               // granted; lastFetchAt = 1200
        #expect(outcome.granted)
        gate.releaseAutonomous(dayKey: "D", restoringLastFetchAt: outcome.priorLastFetchAt)   // back to 600
        // As if the failed wake never happened: at 1200, 1200 - 600 >= 600 → granted.
        #expect(gate.tryAcquire(.background, dayKey: "D"))
    }

    /// The exit-criterion test: across a simulated day of mixed-surface attempts, the
    /// autonomous spend never exceeds the cap and autonomous calls are always at
    /// least `minInterval` apart.
    @Test func aSimulatedDayStaysUnderCapAndRespectsSpacing() {
        let clock = Clock(Date(timeIntervalSince1970: 0))
        let gate = FetchGate(config: .init(minInterval: 600, dailyCap: 20),
                             store: InMemoryFetchLedgerStore(), now: { clock.date })
        var autonomous = 0
        var lastAutonomousAt: Date?
        for tick in 0..<288 {   // 24h, one attempt every 5 minutes
            clock.date = Date(timeIntervalSince1970: TimeInterval(tick) * 300)
            let surface: FetchSurface = tick % 4 == 0 ? .foreground : (tick % 2 == 0 ? .background : .widget)
            if gate.tryAcquire(surface, dayKey: "D"), surface != .foreground {
                if let last = lastAutonomousAt {
                    #expect(clock.date.timeIntervalSince(last) >= 600)
                }
                lastAutonomousAt = clock.date
                autonomous += 1
            }
        }
        #expect(autonomous <= 20)
    }
}
