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
        #expect(GestoSettings.default.disabledActions.isEmpty)
        #expect(GestoSettings() == .default)
    }

    @Test("nil data gives defaults")
    func nilDataGivesDefaults() {
        #expect(GestoSettings.decoded(from: nil) == .default)
    }

    @Test("encoded value round-trips")
    func roundTrip() throws {
        let settings = GestoSettings(gesturesEnabled: false, disabledActions: [.closeWindow, .undo])
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("encoded JSON is stable")
    func encodedJSONIsStable() throws {
        let json = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        #expect(json == #"{"disabledActions":[],"gesturesEnabled":true}"#)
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

    /// Numbers must not be read as Bool. Older Foundation decoders were lenient here (0 and 1),
    /// and that is where Darwin and Linux have historically diverged; `0` would flip to `false`.
    @Test("non-boolean values take the default", arguments: [
        #"{"gesturesEnabled":0}"#,
        #"{"gesturesEnabled":1}"#,
        #"{"gesturesEnabled":"false"}"#,
        #"{"gesturesEnabled":[]}"#,
        #"{"gesturesEnabled":{}}"#,
    ])
    func nonBooleanValuesTakeDefault(_ json: String) {
        #expect(decode(json).gesturesEnabled == true)
    }

    @Test("non-UTF-8 binary data gives defaults")
    func binaryDataGivesDefaults() {
        #expect(GestoSettings.decoded(from: Data([0xFF, 0xFE, 0x00, 0x80])) == .default)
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

    // MARK: - Disabled actions (issue #53)

    @Test("disabled actions encode sorted")
    func disabledActionsEncodeSorted() throws {
        let settings = GestoSettings(disabledActions: [.undo, .closeWindow, .back])
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"disabledActions":["back","closeWindow","undo"],"gesturesEnabled":true}"#)
    }

    @Test("stored data from before forward keeps forward on")
    func storedDataFromBeforeForwardKeepsForwardOn() {
        let settings = decode(#"{"disabledActions":["back","undo"],"gesturesEnabled":true}"#)
        #expect(settings.disabledActions == [.back, .undo])
        #expect(settings.isActionEnabled(.forward))
    }

    @Test("forward round-trips")
    func forwardRoundTrips() throws {
        let settings = GestoSettings(disabledActions: [.forward, .back])
        let data = try settings.encodedData()
        #expect(String(decoding: data, as: UTF8.self) == #"{"disabledActions":["back","forward"],"gesturesEnabled":true}"#)
        #expect(GestoSettings.decoded(from: data) == settings)
    }

    @Test("stored data without disabledActions keeps every action on")
    func missingDisabledActionsKeepsEveryActionOn() {
        let settings = decode(#"{"gesturesEnabled":false}"#)
        #expect(settings.disabledActions.isEmpty)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("unknown action names are dropped, known names kept")
    func unknownActionNamesAreDropped() {
        #expect(decode(#"{"disabledActions":["undo","teleport","closeWindow"]}"#).disabledActions == [.undo, .closeWindow])
    }

    @Test("non-string entries are dropped")
    func nonStringEntriesAreDropped() {
        #expect(decode(#"{"disabledActions":["undo",3,null,{},["redo"],true]}"#).disabledActions == [.undo])
    }

    @Test("action names are case-sensitive")
    func actionNamesAreCaseSensitive() {
        #expect(decode(#"{"disabledActions":["Undo"]}"#).disabledActions.isEmpty)
    }

    @Test("duplicates collapse")
    func duplicatesCollapse() throws {
        let settings = decode(#"{"disabledActions":["undo","undo"]}"#)
        #expect(settings.disabledActions == [.undo])
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"disabledActions":["undo"],"gesturesEnabled":true}"#)
    }

    @Test("mistyped disabledActions takes the default and keeps siblings", arguments: [#""undo""#, "3", "{}", "null", "true"])
    func mistypedDisabledActionsTakesDefault(_ value: String) {
        let settings = decode(#"{"gesturesEnabled":false,"disabledActions":"# + value + "}")
        #expect(settings.disabledActions.isEmpty)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("unknown names disappear on the next save")
    func unknownNamesDisappearOnNextSave() throws {
        var settings = decode(#"{"disabledActions":["teleport"]}"#)
        settings.setAction(.redo, enabled: false)
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"disabledActions":["redo"],"gesturesEnabled":true}"#)
    }

    @Test("every action is enabled by default", arguments: GestureAction.allCases)
    func everyActionIsEnabledByDefault(_ action: GestureAction) {
        #expect(GestoSettings.default.isActionEnabled(action))
    }

    @Test("setAction switches and is idempotent")
    func setActionSwitchesAndIsIdempotent() {
        var settings = GestoSettings()
        settings.setAction(.undo, enabled: false)
        settings.setAction(.undo, enabled: false)
        #expect(!settings.isActionEnabled(.undo))
        #expect(settings.disabledActions.count == 1)
        settings.setAction(.undo, enabled: true)
        #expect(settings.isActionEnabled(.undo))
        #expect(settings.disabledActions.isEmpty)
    }
}
