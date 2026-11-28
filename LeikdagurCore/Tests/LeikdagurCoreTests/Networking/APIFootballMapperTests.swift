@testable import LeikdagurCore
import Foundation
import Testing

@Suite("APIFootballMapper")
struct APIFootballMapperTests {
    @Test func parsesPlainAndFractionalISODatesToSameInstant() {
        let plain = APIFootballMapper.parseDate("2026-06-13T19:00:00+00:00", timestamp: nil)
        let fractional = APIFootballMapper.parseDate("2026-06-13T19:00:00.000+00:00", timestamp: nil)
        #expect(plain != nil)
        #expect(fractional != nil)
        #expect(plain == fractional)
    }

    @Test func fallsBackToTimestampWhenStringUnparseable() {
        #expect(APIFootballMapper.parseDate("nonsense", timestamp: 1_700_000_000)
                == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test func returnsNilWithNoUsableDate() {
        #expect(APIFootballMapper.parseDate("nonsense", timestamp: nil) == nil)
    }

    @Test func urlIgnoresNilAndEmptyStrings() {
        #expect(APIFootballMapper.url(nil) == nil)
        #expect(APIFootballMapper.url("") == nil)
        #expect(APIFootballMapper.url("https://example.com/a.png") == URL(string: "https://example.com/a.png"))
    }

    @Test func mapsAFullyPopulatedFixture() throws {
        let envelope = try decodeFixtures(SampleJSON.fullFixtures)
        let match = try #require(envelope.response.compactMap(APIFootballMapper.match(from:)).first)
        #expect(match.id == 12345)
        #expect(match.league.name == "Premier League")
        #expect(match.league.country == "England")
        #expect(match.league.round == "Regular Season - 38")
        #expect(match.league.season == 2026)
        #expect(match.home.name == "Manchester United")
        #expect(match.away.name == "Newcastle")
        #expect(match.homeGoals == 2)
        #expect(match.awayGoals == 1)
        #expect(match.status.short == "FT")
        #expect(match.status.phase == .finished)
        #expect(match.outcome == .home)
        #expect(match.scoreText == "2 - 1")
        #expect(match.venueName == "Wembley Stadium")
        #expect(match.venueCity == "London")
        #expect(match.home.logoURL == URL(string: "https://media.api-sports.io/football/teams/33.png"))
    }

    @Test func appliesFallbacksForMissingFields() throws {
        let envelope = try decodeFixtures(SampleJSON.sparseFixture)
        let match = try #require(envelope.response.compactMap(APIFootballMapper.match(from:)).first)
        #expect(match.league.name == "Unknown League")
        #expect(match.league.country == "World")
        #expect(match.home.name == "Home")
        #expect(match.away.name == "Away")
        #expect(match.home.id == -1)
        #expect(match.away.id == -2)
        #expect(match.status.short == "NS")
        #expect(match.status.long == "Not Started")
        #expect(match.venueName == nil)
    }

    @Test func dropsFixtureWithNoParseableKickoff() throws {
        let envelope = try decodeFixtures(SampleJSON.noKickoffFixture)
        #expect(envelope.response.compactMap(APIFootballMapper.match(from:)).isEmpty)
    }

    @Test func mapsCountriesAndRejectsBlankNames() {
        #expect(APIFootballMapper.country(from: CountryDTO(name: "Iceland", code: "IS", flag: nil))?.code == "IS")
        #expect(APIFootballMapper.country(from: CountryDTO(name: nil, code: "XX", flag: nil)) == nil)
        #expect(APIFootballMapper.country(from: CountryDTO(name: "", code: "XX", flag: nil)) == nil)
    }
}
