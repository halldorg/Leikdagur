import Foundation
import Observation

/// Observable holder for the latest rate-limit snapshot. The service pushes into
/// this on every response (via its quota reporter), so the UI can show how many
/// requests are left without spending any.
@MainActor
@Observable
public final class QuotaStore {
    public private(set) var latest: QuotaSnapshot?

    public init() {}

    /// Current budget band, or nil until the first response with rate-limit headers.
    public var band: BudgetBand? { latest?.budgetBand }

    public func update(_ snapshot: QuotaSnapshot) {
        latest = snapshot
    }
}

/// Loads and exposes the account/subscription behind the current key. Refreshed on
/// demand (e.g. when Settings opens) so `/status` is only called when relevant.
@MainActor
@Observable
public final class AccountStore {
    public private(set) var status: APIAccountStatus?
    public private(set) var isLoading = false
    public private(set) var lastError: String?

    private let service: FootballService

    public init(service: FootballService) {
        self.service = service
    }

    /// Forget the loaded account — the key it described was removed or replaced.
    public func reset() {
        status = nil
        lastError = nil
    }

    public func refresh() async {
        isLoading = true
        lastError = nil
        do {
            status = try await service.status()
        } catch {
            lastError = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
        isLoading = false
    }
}
