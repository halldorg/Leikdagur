import Foundation

/// Which surface is asking to spend an API request.
public enum FetchSurface: Sendable {
    /// User-initiated in the foreground app (pull-to-refresh, opening a match).
    case foreground
    /// The background refresh task.
    case background
    /// A widget/lock-screen timeline provider.
    case widget
}

public struct FetchGateConfig: Sendable {
    /// Minimum spacing between any two *autonomous* (background/widget) calls.
    public var minInterval: TimeInterval
    /// Max autonomous calls per day (foreground user actions are not capped here —
    /// they're bounded by user attention).
    public var dailyCap: Int

    public init(minInterval: TimeInterval = 600, dailyCap: Int = 25) {
        self.minInterval = minInterval
        self.dailyCap = dailyCap
    }
}

/// Per-day ledger of autonomous fetch spend. Reset when the day rolls over.
public struct FetchLedger: Codable, Sendable {
    public var dayKey: String
    public var autonomousSpent: Int
    public var lastFetchAt: Date?

    public init(dayKey: String, autonomousSpent: Int = 0, lastFetchAt: Date? = nil) {
        self.dayKey = dayKey
        self.autonomousSpent = autonomousSpent
        self.lastFetchAt = lastFetchAt
    }
}

/// Cross-process storage for the ledger. Implementations must make `mutate` an
/// atomic read-modify-write so the app and the widget process can't both spend the
/// last token.
public protocol FetchLedgerStore: Sendable {
    func mutate<T>(_ body: (inout FetchLedger?) -> T) -> T
}

/// The one rate-limiter every network caller debits, so the *combined* call rate
/// across the app, the background task, and the widget stays under the API ceiling —
/// independent of how often WidgetKit chooses to reload.
public struct FetchGate: Sendable {
    public let config: FetchGateConfig
    private let store: FetchLedgerStore
    private let now: @Sendable () -> Date

    public init(
        config: FetchGateConfig = .init(),
        store: FetchLedgerStore,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.config = config
        self.store = store
        self.now = now
    }

    /// Whether a network call may proceed for `dayKey` from `surface` given the
    /// current budget `band`, recording the spend if granted. Foreground calls are
    /// always allowed (user-bounded); autonomous callers share `dailyCap`, spaced by
    /// `minInterval` (doubled at an amber band), and stop entirely at a red band.
    @discardableResult
    public func tryAcquire(_ surface: FetchSurface, dayKey: String, band: BudgetBand? = nil) -> Bool {
        acquire(surface, dayKey: dayKey, band: band).granted
    }

    /// Like `tryAcquire`, but also reports the `lastFetchAt` that was in effect *before*
    /// a granted autonomous spend, so a caller whose call then turns out to have cost no
    /// provider request can `releaseAutonomous(dayKey:restoringLastFetchAt:)` to undo it
    /// exactly. `priorLastFetchAt` is `nil` when the call is denied (nothing to undo).
    @discardableResult
    public func acquire(_ surface: FetchSurface, dayKey: String, band: BudgetBand? = nil) -> (granted: Bool, priorLastFetchAt: Date?) {
        // Compute everything from `self`/args up front so the closure only touches
        // a local copy of the ledger (no overlapping access to the inout binding).
        let nowDate = now()
        let cap = config.dailyCap
        let interval = (band == .amber) ? config.minInterval * 2 : config.minInterval
        return store.mutate { ledger in
            var current = ledger ?? FetchLedger(dayKey: dayKey)
            if current.dayKey != dayKey {
                current = FetchLedger(dayKey: dayKey)   // day rolled over → reset
            }
            let prior = current.lastFetchAt

            let granted: Bool
            if surface == .foreground {
                granted = true
            } else if band == .red {
                granted = false
            } else if current.autonomousSpent >= cap {
                granted = false
            } else if let last = current.lastFetchAt, nowDate.timeIntervalSince(last) < interval {
                granted = false
            } else {
                granted = true
            }

            if granted {
                current.lastFetchAt = nowDate
                if surface != .foreground { current.autonomousSpent += 1 }
            }
            ledger = current
            return (granted, granted ? prior : nil)
        }
    }

    /// Undo a previously granted autonomous spend that ultimately cost the provider no
    /// request (e.g. a transport failure that never reached the server), restoring the
    /// ledger to its pre-acquire state so the attempt consumes no daily-cap token and
    /// doesn't push the next autonomous call out by `minInterval`. Atomic; pass the
    /// `priorLastFetchAt` returned by the matching `acquire`. Do **not** call this for a
    /// call the server actually answered — that request was billed and must stay counted.
    public func releaseAutonomous(dayKey: String, restoringLastFetchAt previous: Date?) {
        store.mutate { ledger in
            guard var current = ledger, current.dayKey == dayKey else { return }
            if current.autonomousSpent > 0 { current.autonomousSpent -= 1 }
            current.lastFetchAt = previous
            ledger = current
        }
    }
}

// MARK: - Stores

/// In-memory ledger store for tests and single-process use.
public final class InMemoryFetchLedgerStore: FetchLedgerStore, @unchecked Sendable {
    private let lock = NSLock()
    private var ledger: FetchLedger?

    public init(_ ledger: FetchLedger? = nil) { self.ledger = ledger }

    public func mutate<T>(_ body: (inout FetchLedger?) -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return body(&ledger)
    }
}

/// App-Group file-backed ledger store, coordinated across processes.
public struct FileFetchLedgerStore: FetchLedgerStore {
    private let fileName: String

    public init(fileName: String = "fetch-ledger.json") {
        self.fileName = fileName
    }

    public func mutate<T>(_ body: (inout FetchLedger?) -> T) -> T {
        let url = SharedContainer.fileURL(fileName)
        var captured: T?
        var coordError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forMerging, error: &coordError) { dest in
            var ledger = (try? Data(contentsOf: dest))
                .flatMap { try? JSONDecoder().decode(FetchLedger.self, from: $0) }
            captured = body(&ledger)
            if let ledger, let data = try? JSONEncoder().encode(ledger) {
                try? data.write(to: dest, options: .atomic)
            }
        }
        if let captured { return captured }
        // Coordination failed (rare) — run uncoordinated rather than block a caller.
        var ledger: FetchLedger?
        return body(&ledger)
    }
}
