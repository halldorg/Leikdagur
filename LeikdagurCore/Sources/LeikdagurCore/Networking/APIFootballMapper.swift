import Foundation

/// Translates API-Football DTOs into the app's provider-agnostic domain models.
/// This is the single seam where provider-specific JSON meets the rest of the app —
/// a different provider only needs its own mapper, nothing downstream changes.
enum APIFootballMapper {

    // A configured `ISO8601DateFormatter` is thread-safe for parsing (we only ever
    // call `date(from:)`), so sharing one instance is safe despite it not being Sendable.
    nonisolated(unsafe) private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    nonisolated(unsafe) private static let isoFractionalFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parseDate(_ string: String, timestamp: Int?) -> Date? {
        if let date = isoFormatter.date(from: string) { return date }
        if let date = isoFractionalFormatter.date(from: string) { return date }
        if let timestamp { return Date(timeIntervalSince1970: TimeInterval(timestamp)) }
        return nil
    }

    static func url(_ string: String?) -> URL? {
        guard let string, !string.isEmpty else { return nil }
        return URL(string: string)
    }

    /// Returns `nil` for fixtures missing data we can't render around (id, kickoff).
    static func match(from dto: FixtureResponseDTO) -> Match? {
        guard let kickoff = parseDate(dto.fixture.date, timestamp: dto.fixture.timestamp) else {
            return nil
        }

        let status = MatchStatus(
            short: dto.fixture.status.short ?? "NS",
            long: dto.fixture.status.long ?? "Not Started",
            elapsed: dto.fixture.status.elapsed
        )

        let league = League(
            id: dto.league.id,
            name: dto.league.name ?? "Unknown League",
            country: dto.league.country ?? "World",
            logoURL: url(dto.league.logo),
            round: dto.league.round,
            season: dto.league.season
        )

        let home = Team(
            id: dto.teams.home.id ?? -1,
            name: dto.teams.home.name ?? "Home",
            logoURL: url(dto.teams.home.logo)
        )

        let away = Team(
            id: dto.teams.away.id ?? -2,
            name: dto.teams.away.name ?? "Away",
            logoURL: url(dto.teams.away.logo)
        )

        return Match(
            id: dto.fixture.id,
            kickoff: kickoff,
            status: status,
            league: league,
            home: home,
            away: away,
            homeGoals: dto.goals.home,
            awayGoals: dto.goals.away,
            venueName: dto.fixture.venue?.name,
            venueCity: dto.fixture.venue?.city
        )
    }

    static func country(from dto: CountryDTO) -> Country? {
        guard let name = dto.name, !name.isEmpty else { return nil }
        return Country(name: name, code: dto.code)
    }

    static func accountStatus(from dto: StatusResponseDTO?) -> APIAccountStatus {
        APIAccountStatus(
            planName: dto?.subscription?.plan,
            accountEmail: dto?.account?.email,
            subscriptionActive: dto?.subscription?.active,
            requestsToday: dto?.requests?.current,
            dailyLimit: dto?.requests?.limitDay
        )
    }

    // MARK: Fixture detail

    static func matchDetail(from dto: FixtureResponseDTO) -> MatchDetail {
        let events = (dto.events ?? []).enumerated().map { index, event in
            MatchEvent(
                id: index,
                minute: event.time?.elapsed,
                extraMinute: event.time?.extra,
                teamId: event.team?.id,
                teamName: event.team?.name,
                playerName: event.player?.name,
                assistName: event.assist?.name,
                type: event.type ?? "",
                detail: event.detail ?? ""
            )
        }

        let lineups = (dto.lineups ?? []).enumerated().map { index, lineup in
            TeamLineup(
                id: lineup.team?.id ?? index,
                teamName: lineup.team?.name ?? "Team",
                formation: lineup.formation,
                coachName: lineup.coach?.name,
                startXI: lineupPlayers(lineup.startXI),
                substitutes: lineupPlayers(lineup.substitutes)
            )
        }

        let statistics = (dto.statistics ?? []).enumerated().map { index, entry in
            TeamMatchStats(
                id: entry.team?.id ?? index,
                teamName: entry.team?.name ?? "Team",
                items: (entry.statistics ?? []).enumerated().compactMap { itemIndex, item in
                    guard let label = item.type else { return nil }
                    // Index-prefixed id stays unique even if a label repeats.
                    return StatItem(id: "\(itemIndex)-\(label)", label: label, value: statValue(item.value))
                }
            )
        }

        return MatchDetail(events: events, lineups: lineups, statistics: statistics)
    }

    private static func lineupPlayers(_ slots: [LineupSlotDTO]?) -> [LineupPlayer] {
        (slots ?? []).enumerated().compactMap { index, slot in
            guard let player = slot.player, let name = player.name else { return nil }
            return LineupPlayer(id: player.id ?? index, name: name, number: player.number, position: player.pos)
        }
    }

    /// API-Football stat values are heterogeneous (Int, "55%", or null) — normalise
    /// to a clean display string (whole numbers without a trailing ".0").
    private static func statValue(_ value: JSONValue?) -> String {
        switch value {
        case .none, .some(.null):
            return "—"
        case .some(.string(let string)):
            return string.isEmpty ? "—" : string
        case .some(.number(let number)):
            guard number.isFinite else { return "—" }
            // Guard the Int() conversion — it traps on out-of-range doubles.
            if number == number.rounded(), abs(number) < 9_007_199_254_740_992 {
                return String(Int(number))
            }
            return String(number)
        case .some(.bool(let flag)):
            return flag ? "Yes" : "No"
        case .some(let other):
            return other.description
        }
    }
}
