import BackgroundTasks
import Foundation
import LeikdagurCore
import WidgetKit

/// Drives the app's single background refresh. On a system-granted launch it asks
/// the shared `FetchGate` whether an autonomous call is allowed and, if so, fetches
/// today's fixtures once and republishes the widget snapshot. The gate — not how
/// often the system wakes us — is what keeps combined app + background + widget
/// spend under the API ceiling, so it's safe to be woken liberally.
///
/// Registration is handled by the `.backgroundTask(.appRefresh:)` scene modifier in
/// `LeikdagurMobileApp`; this type owns the work and the (re)scheduling.
enum BackgroundRefresh {
    /// Must match the `BGTaskSchedulerPermittedIdentifiers` entry in Info.plist and
    /// the `.backgroundTask(.appRefresh:)` registration on the scene.
    static let taskID = "io.halldor.leikdagur.refresh"

    /// Ask the system to wake us later. `earliestBeginDate` is only a hint; the
    /// system schedules opportunistically. `submit` throws on the simulator and when
    /// Background App Refresh is disabled — swallowed, since this is best-effort.
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// The work performed on each background launch. Cancellation-aware: the system
    /// cancels the surrounding task as our time budget runs out, which propagates
    /// through the `URLSession` await, so we simply skip publishing a partial result.
    static func handle() async {
        // No key → nothing to fetch. Check before debiting the gate so a keyless
        // wake-up doesn't waste a budget token on a request that can't be made.
        let readKey = APIKeyStore.keychainReader()
        guard let key = readKey(), !key.trimmingCharacters(in: .whitespaces).isEmpty else { return }

        let timezone = TimeZone.current
        let todayKey = DayKey.string(for: Date(), timezone: timezone)

        // Debit the cross-process budget BEFORE spending the call. Denied means it's
        // too soon, over the daily cap, or a red budget band — do nothing this cycle.
        let gate = FetchGate(store: FileFetchLedgerStore())
        let (granted, priorLastFetchAt) = gate.acquire(.background, dayKey: todayKey, band: SharedQuota.band())
        guard granted else { return }

        let service = APIFootballService(
            apiKeyProvider: readKey,
            quotaReporter: { SharedQuota.persist($0) }
        )
        do {
            let matches = try await service.fixtures(on: Date(), timezone: timezone)
            // Torn down after the call returned: the request was billed, so keep the
            // token; just don't publish a result while we're being suspended.
            guard !Task.isCancelled else { return }
            SharedDayStore().write(
                .scoped(dayKey: todayKey,
                        fetchedAt: Date(),
                        from: matches,
                        favoriteCountries: SharedFavorites.read(),
                        hideFriendlies: SharedFlags.readHideFriendlies())
            )
            WidgetCenter.shared.reloadAllTimelines()
        } catch APIError.transport {
            // A transport failure most likely never reached the server, so it cost no
            // provider request — refund the token so this wasted wake neither consumes
            // the daily cap nor delays the next refresh.
            //
            // Cancellation lands here too, and is refunded for the same reason: when the
            // system reclaims our time budget, URLSession throws URLError.cancelled,
            // which `fetchData` wraps as `.transport`. A request torn down mid-flight may
            // never have been billed, so refunding is the conservative call.
            gate.releaseAutonomous(dayKey: todayKey, restoringLastFetchAt: priorLastFetchAt)
        } catch {
            // Any server-observed failure (rate-limited, unauthorized, http, decoding,
            // provider) WAS billed, so the token deliberately stays counted.
        }
    }
}
