@testable import LeikdagurCore
import Foundation
import Testing

@Suite("APIFootballErrors decoding")
struct APIFootballErrorsTests {
    @Test func emptyArrayMeansSuccess() throws {
        let errors = try decodeErrors("[]")
        #expect(errors.isEmpty)
        #expect(errors.keys.isEmpty)
        #expect(errors.messages.isEmpty)
    }

    @Test func dictionaryKeepsKeysForClassification() throws {
        let errors = try decodeErrors(#"{"token":"Invalid API key"}"#)
        #expect(!errors.isEmpty)
        #expect(errors.keys == ["token"])
        #expect(errors.messages == ["Invalid API key"])
    }

    @Test func multipleKeysAreSortedDeterministically() throws {
        let errors = try decodeErrors(#"{"token":"bad","requests":"limit"}"#)
        #expect(errors.keys == ["requests", "token"])
        #expect(errors.messages == ["limit", "bad"])
    }

    @Test func blankMessageFallsBackToKey() throws {
        let errors = try decodeErrors(#"{"plan":""}"#)
        #expect(errors.messages == ["plan"])
    }

    @Test func plainArrayOfMessages() throws {
        let errors = try decodeErrors(#"["Something went wrong"]"#)
        #expect(errors.keys.isEmpty)
        #expect(errors.messages == ["Something went wrong"])
    }

    @Test func unrecognisedShapeIsSurfacedNotSwallowed() throws {
        let errors = try decodeErrors(#"{"token":{"nested":true}}"#)
        #expect(!errors.isEmpty)
        #expect(errors.messages.first?.contains("Unexpected error payload") == true)
    }
}
