@testable import LeikdagurCore
import Testing

@Suite("Country flag emoji")
struct CountryTests {
    @Test func validISOCodesProduceRegionalIndicatorFlags() {
        #expect(Country.flagEmoji(for: "IS") == "🇮🇸")
        #expect(Country.flagEmoji(for: "GB") == "🇬🇧")
        #expect(Country.flagEmoji(for: "es") == "🇪🇸")   // lower-case input is upper-cased
    }

    @Test("Missing or malformed codes fall back to the globe",
          arguments: [nil, "", "U", "USA", "G1", "12", "A!"] as [String?])
    func fallbackToGlobe(code: String?) {
        #expect(Country.flagEmoji(for: code) == "🌍")
    }

    @Test func identityIsTheName() {
        let country = Country(name: "Iceland", code: "IS")
        #expect(country.id == "Iceland")
        #expect(country.flagEmoji == "🇮🇸")
    }
}
