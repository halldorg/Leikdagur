@testable import LeikdagurCore
import Foundation
import Testing

@Suite("Match detail mapping")
struct MatchDetailTests {
    private func detail(_ json: String) throws -> MatchDetail {
        let dto = try #require(try decodeFixtures(json).response.first)
        return APIFootballMapper.matchDetail(from: dto)
    }

    @Test func mapsEvents() throws {
        let d = try detail(SampleJSON.fixtureDetail)
        #expect(d.events.count == 2)
        let goal = d.events[0]
        #expect(goal.type == "Goal")
        #expect(goal.minute == 25)
        #expect(goal.minuteText == "25'")
        #expect(goal.playerName == "Marcus Rashford")
        #expect(goal.assistName == "Bruno Fernandes")
        let card = d.events[1]
        #expect(card.type == "Card")
        #expect(card.detail == "Yellow Card")
        #expect(card.assistName == nil)
        #expect(card.minuteText == "40+2'")   // elapsed 40, extra 2
    }

    @Test func mapsLineups() throws {
        let d = try detail(SampleJSON.fixtureDetail)
        #expect(d.lineups.count == 2)
        let united = d.lineups[0]
        #expect(united.teamName == "Manchester United")
        #expect(united.formation == "4-2-3-1")
        #expect(united.coachName == "Erik ten Hag")
        #expect(united.startXI.count == 2)
        #expect(united.substitutes.count == 1)
        #expect(united.startXI.first?.number == 10)
        #expect(united.startXI.first?.position == "F")
        #expect(d.lineups[1].substitutes.isEmpty)
    }

    @Test func mapsStatisticsWithHeterogeneousValues() throws {
        let d = try detail(SampleJSON.fixtureDetail)
        #expect(d.statistics.count == 2)
        let home = d.statistics[0]
        #expect(home.items.first { $0.label == "Shots on Goal" }?.value == "6")    // Int → "6", not "6.0"
        #expect(home.items.first { $0.label == "Ball Possession" }?.value == "58%") // string passthrough
        #expect(home.items.first { $0.label == "Total Shots" }?.value == "—")       // null → em dash
    }

    @Test func dateQueryFixtureHasEmptyDetail() throws {
        // The plain /fixtures?date= shape carries no embedded events/lineups/stats.
        let d = try detail(SampleJSON.twoFixturesUnsorted)
        #expect(d.isEmpty)
    }

    @Test func statValueKeepsFractionalNumbersAndSurvivesHugeValues() throws {
        let json = #"""
        {"errors":[],"results":1,"response":[
          {"fixture":{"id":1,"date":"2026-06-13T18:00:00+00:00","timestamp":1781719200,"status":{"long":"x","short":"FT","elapsed":90}},
           "league":{"id":1,"name":"L","country":"C"},
           "teams":{"home":{"id":1,"name":"H"},"away":{"id":2,"name":"A"}},
           "goals":{"home":null,"away":null},
           "statistics":[{"team":{"id":1,"name":"H"},"statistics":[
             {"type":"Expected Goals","value":2.5},
             {"type":"Huge","value":99999999999999999999}
           ]}]}
        ]}
        """#
        let dto = try #require(try decodeFixtures(json).response.first)
        let items = APIFootballMapper.matchDetail(from: dto).statistics.first?.items ?? []
        #expect(items.first { $0.label == "Expected Goals" }?.value == "2.5")
        // Out-of-range double must not trap the mapper.
        #expect(items.first { $0.label == "Huge" }?.value != nil)
    }
}
