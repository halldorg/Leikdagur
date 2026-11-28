import Foundation

/// Provider-agnostic football data source. Views and view models depend only on
/// this protocol, so swapping API-Football for another provider (or a mock in
/// tests/previews) is a one-line change at the composition root.
public protocol FootballService: Sendable {
    /// All fixtures kicking off on `date` (as interpreted in `timezone`), across
    /// every competition the provider exposes. Callers filter by country locally.
    func fixtures(on date: Date, timezone: TimeZone) async throws -> [Match]

    /// The provider's country directory — used to enrich fixtures with ISO codes
    /// (and therefore flags). Best-effort: callers treat failure as non-fatal.
    func countries() async throws -> [Country]

    /// The account/subscription behind the current key — plan, limits, and usage.
    func status() async throws -> APIAccountStatus

    /// Rich detail for one fixture (events, lineups, statistics), hydrated from a
    /// single provider call — fetched on demand, never as part of the list load.
    func fixtureDetail(id: Int) async throws -> MatchDetail
}
