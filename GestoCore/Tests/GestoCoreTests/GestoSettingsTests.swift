import Foundation
import Testing
@testable import GestoCore

@Suite("GestoSettings")
struct GestoSettingsTests {
    private func decode(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    @Test("defaults are documented")
    func defaultsAreDocumented() {
        #expect(GestoSettings.default.gesturesEnabled == true)
        #expect(GestoSettings() == .default)
    }

    @Test("nil data gives defaults")
    func nilDataGivesDefaults() {
        #expect(GestoSettings.decoded(from: nil) == .default)
    }

    @Test("encoded value round-trips")
    func roundTrip() throws {
        let settings = GestoSettings(gesturesEnabled: false)
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("encoded JSON is stable")
    func encodedJSONIsStable() throws {
        let json = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        #expect(json == #"{"gesturesEnabled":true}"#)
    }

    @Test("invalid data gives defaults", arguments: ["", "not json", "[]", "null", "42", "{"])
    func invalidDataGivesDefaults(_ json: String) {
        #expect(decode(json) == .default)
    }

    @Test("missing field takes its default")
    func missingFieldTakesDefault() {
        #expect(decode("{}").gesturesEnabled == true)
    }

    @Test("mistyped field takes its default")
    func mistypedFieldTakesDefault() {
        #expect(decode(#"{"gesturesEnabled":"no"}"#).gesturesEnabled == true)
    }

    @Test("null field takes its default")
    func nullFieldTakesDefault() {
        #expect(decode(#"{"gesturesEnabled":null}"#).gesturesEnabled == true)
    }

    @Test("unknown keys are ignored")
    func unknownKeysAreIgnored() {
        #expect(decode(#"{"gesturesEnabled":false,"futureOption":3}"#).gesturesEnabled == false)
    }

    @Test("stored value survives a nested unknown sibling")
    func storedValueSurvivesUnknownSibling() {
        #expect(decode(#"{"gesturesEnabled":false,"futureOption":{"nested":[1,2]}}"#).gesturesEnabled == false)
    }
}
