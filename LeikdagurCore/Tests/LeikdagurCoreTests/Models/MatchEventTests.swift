@testable import LeikdagurCore
import Testing

@Suite("MatchEvent.secondaryText")
struct MatchEventTests {
    private func event(type: String, player: String?, assist: String?, detail: String = "") -> MatchEvent {
        MatchEvent(id: 1, minute: 45, extraMinute: nil, teamId: 1, teamName: "City",
                   playerName: player, assistName: assist, type: type, detail: detail)
    }

    @Test func goalWithAssistIsLabeledAssist() {
        #expect(event(type: "Goal", player: "Haaland", assist: "De Bruyne", detail: "Normal Goal")
            .secondaryText == "assist: De Bruyne")
    }

    @Test func substitutionLabelsTheOutgoingPlayerAsOffNotAssist() {
        // API-Football: player = coming on, assist = going off — never an assist.
        #expect(event(type: "subst", player: "Foden", assist: "Silva", detail: "Substitution 1")
            .secondaryText == "off: Silva")
    }

    @Test func substitutionWithoutOutgoingFallsBackToDetail() {
        #expect(event(type: "subst", player: "Foden", assist: nil, detail: "Substitution 1")
            .secondaryText == "Substitution 1")
    }

    @Test func nonSubstNonAssistFallsBackToDetail() {
        #expect(event(type: "Card", player: "Ramos", assist: nil, detail: "Yellow Card")
            .secondaryText == "Yellow Card")
    }

    @Test func noPlayerAndNoAssistHasNoSecondary() {
        #expect(event(type: "Var", player: nil, assist: nil, detail: "").secondaryText == nil)
    }
}
