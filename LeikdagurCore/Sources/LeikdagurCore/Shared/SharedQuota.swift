import Foundation

/// The last-known daily request budget, persisted in the shared App-Group defaults
/// so a *separate* process (the background refresh task, a future self-fetching
/// widget) can consult the budget band before spending a call. The foreground app
/// writes it from every response's rate-limit headers; autonomous callers read it.
///
/// Only the two daily bounds are stored — the band itself is always derived through
/// `QuotaSnapshot.budgetBand`, so the red/amber thresholds have a single definition.
public enum SharedQuota {
    private static let limitKey = "quota.dailyLimit"
    private static let remainingKey = "quota.dailyRemaining"
    private static let recordedAtKey = "quota.recordedAt"
    /// The provider's daily counter is taken to reset at 00:00 UTC. If it resets at
    /// another hour the cost is one early background call, whose response headers
    /// put the correct band straight back.
    private static let resetTimezone = TimeZone(secondsFromGMT: 0)!

    /// Record the daily bounds from a fresh snapshot. Missing values are left as-is
    /// so a partial snapshot never erases a known bound.
    public static func persist(
        _ snapshot: QuotaSnapshot,
        into defaults: UserDefaults = SharedContainer.defaults,
        now: Date = Date()
    ) {
        if let limit = snapshot.dailyLimit { defaults.set(limit, forKey: limitKey) }
        if let remaining = snapshot.dailyRemaining {
            defaults.set(remaining, forKey: remainingKey)
            defaults.set(now.timeIntervalSince1970, forKey: recordedAtKey)
        }
    }

    /// The budget band derived from the last persisted bounds, or `nil` until both
    /// are known (so callers fall back to cap/spacing limits only).
    ///
    /// Also `nil` once the remaining count is from an earlier provider day: the
    /// counter has reset since, and a day that ended red would otherwise keep the
    /// background refresh shut out until the app is next opened by hand.
    public static func band(
        from defaults: UserDefaults = SharedContainer.defaults,
        now: Date = Date()
    ) -> BudgetBand? {
        guard defaults.object(forKey: limitKey) != nil,
              defaults.object(forKey: remainingKey) != nil,
              let recordedAt = defaults.object(forKey: recordedAtKey) as? Double,
              DayKey.string(for: Date(timeIntervalSince1970: recordedAt), timezone: resetTimezone)
                == DayKey.string(for: now, timezone: resetTimezone) else { return nil }
        let snapshot = QuotaSnapshot(
            dailyLimit: defaults.integer(forKey: limitKey),
            dailyRemaining: defaults.integer(forKey: remainingKey)
        )
        return snapshot.budgetBand
    }
}
