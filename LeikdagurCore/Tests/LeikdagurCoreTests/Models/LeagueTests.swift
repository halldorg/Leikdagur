@testable import LeikdagurCore
import Testing

@Suite("League friendly detection")
struct LeagueTests {
    private func league(_ name: String) -> League {
        League(id: 1, name: name, country: "World", logoURL: nil, round: nil)
    }

    @Test(arguments: [
        "Friendlies", "Club Friendlies", "Friendlies Clubs",
        "International Friendlies", "friendlies clubs", "Pre-Season Friendlies",
    ])
    func friendlyNamesAreDetected(_ name: String) {
        #expect(league(name).isFriendly)
    }

    @Test(arguments: [
        "Premier League", "La Liga", "World Cup", "Championship",
        "Serie A", "Úrvalsdeild", "UEFA Champions League",
    ])
    func competitiveNamesAreNot(_ name: String) {
        #expect(league(name).isFriendly == false)
    }
}
