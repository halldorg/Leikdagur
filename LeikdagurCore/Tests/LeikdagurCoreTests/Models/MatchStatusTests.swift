@testable import LeikdagurCore
import Testing

@Suite("MatchStatus phase mapping")
struct MatchStatusTests {
    @Test("Scheduled codes map to .scheduled", arguments: ["NS", "TBD", "ns", "tbd"])
    func scheduled(code: String) {
        #expect(MatchStatus.phase(forShortCode: code) == .scheduled)
    }

    @Test("Live codes map to .live", arguments: ["1H", "2H", "ET", "BT", "P", "LIVE", "INT"])
    func live(code: String) {
        #expect(MatchStatus.phase(forShortCode: code) == .live)
    }

    @Test func halftimeMapsToHalftime() {
        #expect(MatchStatus.phase(forShortCode: "HT") == .halftime)
    }

    @Test("Finished codes map to .finished", arguments: ["FT", "AET", "PEN", "AWD", "WO", "ABD"])
    func finished(code: String) {
        #expect(MatchStatus.phase(forShortCode: code) == .finished)
    }

    @Test func interruptedStatesMapDistinctly() {
        #expect(MatchStatus.phase(forShortCode: "SUSP") == .suspended)
        #expect(MatchStatus.phase(forShortCode: "PST") == .postponed)
        #expect(MatchStatus.phase(forShortCode: "CANC") == .cancelled)
    }

    @Test("Unrecognised codes map to .unknown", arguments: ["XYZ", "", "99", "halftime"])
    func unknown(code: String) {
        #expect(MatchStatus.phase(forShortCode: code) == .unknown)
    }

    @Test func isLiveOnlyDuringPlayOrHalftime() {
        #expect(status("1H").isLive)
        #expect(status("HT").isLive)
        #expect(!status("FT").isLive)
        #expect(!status("NS").isLive)
    }

    @Test("hasStarted reflects whether a scoreline is meaningful",
          arguments: zip(
            ["NS", "PST", "CANC", "1H", "HT", "FT", "SUSP", "ZZ"],
            [false, false, false, true, true, true, true, true]
          ))
    func hasStarted(code: String, expected: Bool) {
        #expect(status(code).hasStarted == expected)
    }

    private func status(_ short: String) -> MatchStatus {
        MatchStatus(short: short, long: short, elapsed: nil)
    }
}
