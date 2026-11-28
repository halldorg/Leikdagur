@testable import LeikdagurCore
import Foundation

// MARK: - Domain builders

/// Builds a `Match` with sensible defaults; override only what a test cares about.
func makeMatch(
    id: Int = 1,
    leagueId: Int = 39,
    leagueName: String = "Premier League",
    country: String = "England",
    round: String? = nil,
    kickoff: TimeInterval = 1_781_722_800,
    short: String = "NS",
    homeGoals: Int? = nil,
    awayGoals: Int? = nil
) -> Match {
    Match(
        id: id,
        kickoff: Date(timeIntervalSince1970: kickoff),
        status: MatchStatus(short: short, long: short, elapsed: nil),
        league: League(id: leagueId, name: leagueName, country: country, logoURL: nil, round: round),
        home: Team(id: id * 10, name: "Home \(id)", logoURL: nil),
        away: Team(id: id * 10 + 1, name: "Away \(id)", logoURL: nil),
        homeGoals: homeGoals,
        awayGoals: awayGoals,
        venueName: nil,
        venueCity: nil
    )
}

enum SampleData {
    /// Six fixtures over three countries: England 3 (Premier League 2 + Championship 1),
    /// Spain 2, Iceland 1. Kickoffs are arranged so league ordering is deterministic.
    static let matches: [Match] = [
        makeMatch(id: 1, leagueId: 39,  leagueName: "Premier League", country: "England", kickoff: 100),
        makeMatch(id: 2, leagueId: 39,  leagueName: "Premier League", country: "England", kickoff: 200),
        makeMatch(id: 3, leagueId: 40,  leagueName: "Championship",   country: "England", kickoff: 150),
        makeMatch(id: 4, leagueId: 140, leagueName: "La Liga",        country: "Spain",   kickoff: 300),
        makeMatch(id: 5, leagueId: 140, leagueName: "La Liga",        country: "Spain",   kickoff: 120),
        makeMatch(id: 6, leagueId: 164, leagueName: "Úrvalsdeild",    country: "Iceland", kickoff: 400),
    ]

    /// Directory used to enrich countries with ISO codes / flags.
    static let countries: [Country] = [
        Country(name: "England", code: "GB"),
        Country(name: "Spain",   code: "ES"),
        Country(name: "Iceland", code: "IS"),
    ]
}

// MARK: - Decoding helpers

func decodeFixtures(_ json: String) throws -> APIFootballEnvelope<FixtureResponseDTO> {
    try JSONDecoder().decode(APIFootballEnvelope<FixtureResponseDTO>.self, from: Data(json.utf8))
}

func decodeErrors(_ json: String) throws -> APIFootballErrors {
    try JSONDecoder().decode(APIFootballErrors.self, from: Data(json.utf8))
}

// MARK: - APIError case label

extension APIError {
    /// The case name, decoupled from user-facing message text, so assertions don't
    /// break when wording changes.
    var caseName: String {
        switch self {
        case .missingAPIKey: return "missingAPIKey"
        case .unauthorized:  return "unauthorized"
        case .rateLimited:   return "rateLimited"
        case .http:          return "http"
        case .provider:      return "provider"
        case .decoding:      return "decoding"
        case .transport:     return "transport"
        }
    }
}

// MARK: - Sample JSON (API-Football v3 shapes)

enum SampleJSON {
    /// A complete, finished fixture with every field populated.
    static let fullFixtures = #"""
    {
      "get": "fixtures",
      "errors": [],
      "results": 1,
      "paging": { "current": 1, "total": 1 },
      "response": [
        {
          "fixture": {
            "id": 12345,
            "referee": "M. Oliver",
            "timezone": "UTC",
            "date": "2026-06-13T19:00:00+00:00",
            "timestamp": 1781722800,
            "venue": { "id": 556, "name": "Wembley Stadium", "city": "London" },
            "status": { "long": "Match Finished", "short": "FT", "elapsed": 90 }
          },
          "league": {
            "id": 39, "name": "Premier League", "country": "England",
            "logo": "https://media.api-sports.io/football/leagues/39.png",
            "flag": "https://media.api-sports.io/flags/gb.svg",
            "season": 2026, "round": "Regular Season - 38"
          },
          "teams": {
            "home": { "id": 33, "name": "Manchester United", "logo": "https://media.api-sports.io/football/teams/33.png", "winner": true },
            "away": { "id": 34, "name": "Newcastle", "logo": "https://media.api-sports.io/football/teams/34.png", "winner": false }
          },
          "goals": { "home": 2, "away": 1 },
          "score": { "halftime": { "home": 1, "away": 0 } }
        }
      ]
    }
    """#

    /// A fixture whose optional fields are all null — exercises the mapper fallbacks.
    static let sparseFixture = #"""
    {
      "errors": [],
      "results": 1,
      "response": [
        {
          "fixture": {
            "id": 999,
            "date": "2026-06-13T15:00:00+00:00",
            "timestamp": null,
            "timezone": null,
            "venue": { "id": null, "name": null, "city": null },
            "status": { "long": null, "short": null, "elapsed": null }
          },
          "league": { "id": 0, "name": null, "country": null, "logo": null, "flag": null, "season": null, "round": null },
          "teams": {
            "home": { "id": null, "name": null, "logo": null, "winner": null },
            "away": { "id": null, "name": null, "logo": null, "winner": null }
          },
          "goals": { "home": null, "away": null }
        }
      ]
    }
    """#

    /// A fixture with neither a parseable date nor a timestamp — must be dropped.
    static let noKickoffFixture = #"""
    {
      "errors": [],
      "results": 1,
      "response": [
        {
          "fixture": { "id": 1, "date": "", "timestamp": null, "status": { "long": "x", "short": "NS", "elapsed": null } },
          "league": { "id": 1, "name": "L", "country": "C" },
          "teams": { "home": { "id": 1, "name": "H" }, "away": { "id": 2, "name": "A" } },
          "goals": { "home": null, "away": null }
        }
      ]
    }
    """#

    /// Two fixtures listed out of kickoff order (20:00 before 18:00) to prove sorting.
    static let twoFixturesUnsorted = #"""
    {
      "errors": [],
      "results": 2,
      "response": [
        {
          "fixture": { "id": 2, "date": "2026-06-13T20:00:00+00:00", "timestamp": 1781726400, "status": { "long": "Not Started", "short": "NS", "elapsed": null } },
          "league": { "id": 39, "name": "Premier League", "country": "England" },
          "teams": { "home": { "id": 1, "name": "A" }, "away": { "id": 2, "name": "B" } },
          "goals": { "home": null, "away": null }
        },
        {
          "fixture": { "id": 1, "date": "2026-06-13T18:00:00+00:00", "timestamp": 1781719200, "status": { "long": "Not Started", "short": "NS", "elapsed": null } },
          "league": { "id": 39, "name": "Premier League", "country": "England" },
          "teams": { "home": { "id": 3, "name": "C" }, "away": { "id": 4, "name": "D" } },
          "goals": { "home": null, "away": null }
        }
      ]
    }
    """#

    /// A `/status` success body: response is a single object (not an array).
    static let statusResponse = #"""
    {
      "get": "status",
      "errors": [],
      "results": 1,
      "response": {
        "account": { "firstname": "Ada", "lastname": "L", "email": "ada@example.com" },
        "subscription": { "plan": "Free", "end": "2026-12-31T23:59:59+00:00", "active": true },
        "requests": { "current": 42, "limit_day": 100 }
      }
    }
    """#

    /// A `/fixtures?id=` body with events, lineups, and statistics embedded — the
    /// single-call hydrate. Stat values mix Int, "55%"-style strings, and null.
    static let fixtureDetail = #"""
    {
      "get": "fixtures",
      "errors": [],
      "results": 1,
      "response": [
        {
          "fixture": { "id": 12345, "date": "2026-06-13T19:00:00+00:00", "timestamp": 1781722800, "venue": { "id": 556, "name": "Old Trafford", "city": "Manchester" }, "status": { "long": "Match Finished", "short": "FT", "elapsed": 90 } },
          "league": { "id": 39, "name": "Premier League", "country": "England", "season": 2026, "round": "Regular Season - 38" },
          "teams": { "home": { "id": 33, "name": "Manchester United" }, "away": { "id": 34, "name": "Newcastle" } },
          "goals": { "home": 2, "away": 1 },
          "events": [
            { "time": { "elapsed": 25, "extra": null }, "team": { "id": 33, "name": "Manchester United" }, "player": { "id": 1, "name": "Marcus Rashford" }, "assist": { "id": 2, "name": "Bruno Fernandes" }, "type": "Goal", "detail": "Normal Goal" },
            { "time": { "elapsed": 40, "extra": 2 }, "team": { "id": 34, "name": "Newcastle" }, "player": { "id": 3, "name": "Joelinton" }, "assist": { "id": null, "name": null }, "type": "Card", "detail": "Yellow Card" }
          ],
          "lineups": [
            { "team": { "id": 33, "name": "Manchester United" }, "formation": "4-2-3-1", "coach": { "id": 10, "name": "Erik ten Hag" }, "startXI": [ { "player": { "id": 1, "name": "Marcus Rashford", "number": 10, "pos": "F", "grid": "4:1" } }, { "player": { "id": 2, "name": "Bruno Fernandes", "number": 8, "pos": "M", "grid": "3:2" } } ], "substitutes": [ { "player": { "id": 5, "name": "Antony", "number": 21, "pos": "F", "grid": null } } ] },
            { "team": { "id": 34, "name": "Newcastle" }, "formation": "4-3-3", "coach": { "id": 11, "name": "Eddie Howe" }, "startXI": [ { "player": { "id": 3, "name": "Joelinton", "number": 7, "pos": "M", "grid": "3:1" } } ], "substitutes": [] }
          ],
          "statistics": [
            { "team": { "id": 33, "name": "Manchester United" }, "statistics": [ { "type": "Shots on Goal", "value": 6 }, { "type": "Ball Possession", "value": "58%" }, { "type": "Total Shots", "value": null } ] },
            { "team": { "id": 34, "name": "Newcastle" }, "statistics": [ { "type": "Shots on Goal", "value": 3 }, { "type": "Ball Possession", "value": "42%" }, { "type": "Total Shots", "value": 9 } ] }
          ]
        }
      ]
    }
    """#
}
