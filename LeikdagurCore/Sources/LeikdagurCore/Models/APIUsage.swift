import Foundation

/// The provider's rate-limit state, read from response headers — so it costs no
/// extra requests (it piggybacks on calls the app already makes).
public struct QuotaSnapshot: Sendable, Equatable {
    public var dailyLimit: Int? = nil
    public var dailyRemaining: Int? = nil
    public var minuteLimit: Int? = nil
    public var minuteRemaining: Int? = nil

    /// Requests spent today, when both bounds are known.
    public var dailyUsed: Int? {
        guard let dailyLimit, let dailyRemaining else { return nil }
        return max(0, dailyLimit - dailyRemaining)
    }

    /// Coarse, reserve-aware budget signal that drives adaptive behaviour and the
    /// menu-bar/Settings meter. `nil` until the daily bounds are known.
    public var budgetBand: BudgetBand? {
        guard let dailyLimit, let dailyRemaining, dailyLimit > 0 else { return nil }
        let fraction = Double(dailyRemaining) / Double(dailyLimit)
        if dailyRemaining <= 3 || fraction <= 0.03 { return .red }
        if dailyRemaining <= 15 || fraction <= 0.15 { return .amber }
        return .green
    }
}

/// How much of today's request budget is left — green (plenty), amber (getting
/// low, reserve-aware), red (at/near the cap). Request-heavy actions consult this.
public enum BudgetBand: Sendable {
    case green, amber, red
}

/// The account/subscription behind the current API key, from the provider's
/// `/status` endpoint — what this key is actually allowed to do.
public struct APIAccountStatus: Sendable, Equatable {
    public var planName: String? = nil
    public var accountEmail: String? = nil
    public var subscriptionActive: Bool? = nil
    public var requestsToday: Int? = nil
    public var dailyLimit: Int? = nil
}
