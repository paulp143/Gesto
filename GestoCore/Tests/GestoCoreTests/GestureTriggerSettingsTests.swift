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
}
