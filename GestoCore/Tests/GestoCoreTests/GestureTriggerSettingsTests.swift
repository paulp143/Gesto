import Foundation
import Testing
@testable import GestoCore

/// The gesture trigger setting (issue #260): default, storage, lossy decoding and reset.
@Suite("Gesture trigger setting")
struct GestureTriggerSettingsTests {
    private func decode(_ json: String) throws -> GestoSettings {
        try JSONDecoder().decode(GestoSettings.self, from: Data(json.utf8))
    }

    private func encodedJSON(_ settings: GestoSettings) throws -> String {
        String(decoding: try JSONEncoder().encode(settings), as: UTF8.self)
    }

    @Test func defaultIsRightButtonDrag() {
        #expect(GestoSettings.default.gestureTrigger == .secondaryButtonDrag)
    }

    @Test func defaultIsNotWrittenToTheFile() throws {
        let json = try encodedJSON(GestoSettings.default)
        #expect(!json.contains("gestureTrigger"))
    }

    @Test(arguments: GestureTrigger.presets)
    func changedTriggerRoundTrips(trigger: GestureTrigger) throws {
        var settings = GestoSettings.default
        settings.setGestureTrigger(trigger)
        let json = try encodedJSON(settings)
        if trigger == .secondaryButtonDrag {
            #expect(!json.contains("gestureTrigger"))
        } else {
            #expect(json.contains(#""gestureTrigger":"\#(trigger.presetIdentifier ?? "")""#))
        }
        #expect(try decode(json).gestureTrigger == trigger)
    }

    @Test func missingKeyTakesTheDefault() throws {
        #expect(try decode("{}").gestureTrigger == .secondaryButtonDrag)
    }

    @Test(arguments: [#"null"#, #"42"#, #""future""#, #"true"#, #""secondaryButtonDrag ""#])
    func invalidValueTakesTheDefault(value: String) throws {
        let settings = try decode(#"{"gestureTrigger":\#(value)}"#)
        #expect(settings.gestureTrigger == .secondaryButtonDrag)
    }

    @Test func storedValueIsRead() throws {
        #expect(try decode(#"{"gestureTrigger":"optionPrimaryButtonDrag"}"#).gestureTrigger == .optionPrimaryButtonDrag)
    }

    @Test func initializerSetsTheTrigger() {
        let settings = GestoSettings(gestureTrigger: .middleButtonDrag)
        #expect(settings.gestureTrigger == .middleButtonDrag)
    }

    @Test func resettingTheSettingRestoresTheDefaultAndKeepsOtherFields() {
        var settings = GestoSettings.default
        settings.setDirectionTolerance(40)
        settings.setGestureTrigger(.shiftPrimaryButtonDrag)
        #expect(ResettableSetting.gestureTrigger.isModified(in: settings))
        #expect(!ResettableSetting.gestureTrigger.isModified(in: GestoSettings.default))

        ResettableSetting.gestureTrigger.reset(in: &settings)

        #expect(settings.gestureTrigger == .secondaryButtonDrag)
        #expect(!ResettableSetting.gestureTrigger.isModified(in: settings))
        #expect(settings.directionTolerance == 40)
    }

    @Test func presetsStayStrings() throws {
        var settings = GestoSettings.default
        settings.setGestureTrigger(.middleButtonDrag)
        #expect(try encodedJSON(settings).contains(#""gestureTrigger":"middleButtonDrag""#))
    }

    @Test func customButtonIsAnObject() throws {
        var settings = GestoSettings.default
        settings.setGestureTrigger(try #require(GestureTrigger(button: .other(3), modifiers: [.command, .option])))
        let json = try encodedJSON(settings)
        #expect(json.contains(#""button":3"#))
        #expect(json.contains(#""modifiers":["option","command"]"#))
        #expect(try decode(json).gestureTrigger == settings.gestureTrigger)
    }

    @Test func keyTriggerRoundTrips() throws {
        let key = try #require(TriggerKey(code: 105, label: "F13"))
        var settings = GestoSettings.default
        settings.setGestureTrigger(GestureTrigger(key: key, modifiers: [.control]))
        let json = try encodedJSON(settings)
        #expect(json.contains(#""key":105"#))
        #expect(json.contains(#""label":"F13""#))
        #expect(try decode(json).gestureTrigger == settings.gestureTrigger)
    }

    @Test func modifierOnlyRoundTrips() throws {
        var settings = GestoSettings.default
        settings.setGestureTrigger(try #require(GestureTrigger(holding: [.control, .option])))
        let json = try encodedJSON(settings)
        #expect(try decode(json).gestureTrigger == settings.gestureTrigger)
    }

    @Test func objectEqualToPresetIsWrittenAsString() throws {
        let settings = try decode(#"{"gestureTrigger":{"button":2}}"#)
        #expect(settings.gestureTrigger == .middleButtonDrag)
        var changed = settings
        changed.setGestureTrigger(.middleButtonDrag)
        #expect(try encodedJSON(changed).contains(#""gestureTrigger":"middleButtonDrag""#))
    }

    @Test func modifierNamesAreWrittenInFixedOrder() throws {
        let modifiers: PointerModifiers = [.command, .control, .shift, .option]
        #expect(modifiers.encodedNames == ["control", "option", "shift", "command"])
        let settings = try decode(#"{"gestureTrigger":{"button":3,"modifiers":["command","control"]}}"#)
        #expect(settings.gestureTrigger == GestureTrigger(button: .other(3), modifiers: [.control, .command]))
    }

    @Test func labelIsTruncated() throws {
        let long = String(repeating: "x", count: 40)
        let settings = try decode(#"{"gestureTrigger":{"key":65,"label":"\#(long)"}}"#)
        guard case .key(let key) = settings.gestureTrigger.input else {
            Issue.record("expected a key trigger")
            return
        }
        #expect(key.label.count == TriggerKey.maximumLabelLength)
    }

    @Test(arguments: [
        #"{"button":2,"modifiers":["hyper"]}"#,
        #"{"button":3,"key":105,"label":"F13"}"#,
        #"{"button":32}"#,
        #"{"button":0}"#,
        #"{"button":-1}"#,
        #"{"modifiers":[]}"#,
        #"{"key":105,"label":""}"#,
        #"{"key":65535,"label":"X"}"#,
        #"{"key":"x","label":"X"}"#,
    ])
    func invalidObjectTakesTheDefault(object: String) throws {
        let settings = try decode(#"{"gestureTrigger":\#(object)}"#)
        #expect(settings.gestureTrigger == .secondaryButtonDrag)
    }

    @Test(arguments: GestureTrigger.presets)
    func oldStringFilesStillDecode(trigger: GestureTrigger) throws {
        let identifier = try #require(trigger.presetIdentifier)
        #expect(try decode(#"{"gestureTrigger":"\#(identifier)"}"#).gestureTrigger == trigger)
    }

    @Test func controlOptionHoldIsStoredAsAnObjectAndNotListedForLinux() throws {
        #expect(GestureTrigger.controlOptionHold == GestureTrigger(holding: [.control, .option]))
        #expect(GestureTrigger.controlOptionHold.presetIdentifier == nil)
        // The Linux picker shows `presets` by index, so the list must stay as it is.
        #expect(!GestureTrigger.presets.contains(.controlOptionHold))
        var settings = GestoSettings.default
        settings.setGestureTrigger(.controlOptionHold)
        let json = try encodedJSON(settings)
        #expect(json.contains(#""gestureTrigger":{"modifiers":["control","option"]}"#))
        #expect(try decode(json).gestureTrigger == .controlOptionHold)
    }
}
