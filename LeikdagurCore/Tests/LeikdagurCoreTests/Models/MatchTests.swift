@testable import LeikdagurCore
import Testing

@Suite("Match derived values")
struct MatchTests {
    @Test func scoreTextHiddenBeforeKickoff() {
        #expect(makeMatch(short: "NS", homeGoals: 1, awayGoals: 0).scoreText == nil)
        #expect(makeMatch(short: "PST", homeGoals: 2, awayGoals: 2).scoreText == nil)
    }

    @Test func scoreTextShownOnceUnderway() {
        #expect(makeMatch(short: "FT", homeGoals: 2, awayGoals: 1).scoreText == "2 - 1")
        #expect(makeMatch(short: "1H", homeGoals: 0, awayGoals: 0).scoreText == "0 - 0")
        #expect(makeMatch(short: "2H", homeGoals: 1, awayGoals: nil).scoreText == "1 - 0")
    }

    @Test func scoreTextNilWhenStartedWithoutAnyGoals() {
        #expect(makeMatch(short: "FT", homeGoals: nil, awayGoals: nil).scoreText == nil)
    }

    @Test func outcomeOnlyDecidedWhenFinishedWithGoals() {
        #expect(makeMatch(short: "FT", homeGoals: 2, awayGoals: 1).outcome == .home)
        #expect(makeMatch(short: "FT", homeGoals: 1, awayGoals: 2).outcome == .away)
        #expect(makeMatch(short: "FT", homeGoals: 1, awayGoals: 1).outcome == .draw)
        #expect(makeMatch(short: "1H", homeGoals: 2, awayGoals: 1).outcome == .undecided)
        #expect(makeMatch(short: "FT", homeGoals: nil, awayGoals: nil).outcome == .undecided)
    }
}
