import Foundation
import Testing
@testable import GestoCore

/// The pair of triggers and its storage (issue #376).
@Suite("Gesture triggers")
struct GestureTriggersTests {
    private let hold = GestureTrigger(holding: [.control, .option])!
    private let f13 = GestureTrigger(key: TriggerKey(code: 105, label: "F13")!)

    private func decode(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    @Test func aDifferentSecondTriggerIsKept() {
        let triggers = GestureTriggers(.secondaryButtonDrag, second: hold)
        #expect(triggers.first == .secondaryButtonDrag)
        #expect(triggers.second == hold)
        #expect(GestureTriggers(.secondaryButtonDrag).second == nil)
    }

    @Test func theSameInputTwiceTurnsTheSecondOff() {
        let relabelled = GestureTrigger(key: TriggerKey(code: 105, label: "Print")!)
        #expect(GestureTriggers(hold, second: hold).second == nil)
        #expect(GestureTriggers(.middleButtonDrag, second: .middleButtonDrag).second == nil)
        // The label is only for display.
        #expect(GestureTriggers(f13, second: relabelled).second == nil)
    }

    @Test func differentModifiersAreDifferentInputs() {
        let controlF13 = GestureTrigger(key: TriggerKey(code: 105, label: "F13")!, modifiers: [.control])
        #expect(!f13.hasSameInput(as: controlF13))
        #expect(!GestureTrigger.optionPrimaryButtonDrag.hasSameInput(as: .controlPrimaryButtonDrag))
        #expect(!hold.hasSameInput(as: f13))
    }

    @Test func theDefaultHasNoSecondTriggerAndWritesNone() throws {
        #expect(GestoSettings.default.secondGestureTrigger == nil)
        let json = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        #expect(!json.contains("secondGestureTrigger"))
    }

    @Test func everyKindRoundTrips() throws {
        let kinds: [GestureTrigger] = [.middleButtonDrag, .optionPrimaryButtonDrag, GestureTrigger(button: .other(3))!, f13, hold]
        for second in kinds {
            var settings = GestoSettings.default
            settings.setSecondGestureTrigger(second)
            let decoded = GestoSettings.decoded(from: try settings.encodedData())
            #expect(decoded.secondGestureTrigger == second)
            #expect(decoded == settings)
        }
    }

    @Test func theRightButtonIsWrittenAsSecondTrigger() throws {
        let settings = GestoSettings(gestureTrigger: hold, secondGestureTrigger: .secondaryButtonDrag)
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json.contains(#""secondGestureTrigger":"secondaryButtonDrag""#))
    }

    @Test(arguments: ["null", "42", #""future""#, "{}", #"{"modifiers":["fn"]}"#, #""secondaryButtonDrag""#])
    func invalidOrEqualValuesMeanOff(_ value: String) {
        let settings = decode(#"{"gesturesEnabled":false,"secondGestureTrigger":\#(value)}"#)
        #expect(settings.secondGestureTrigger == nil)
        #expect(settings.gestureTrigger == .secondaryButtonDrag)
        #expect(!settings.gesturesEnabled)
    }

    @Test func changingTheFirstKeepsTheSecondUnlessTheyWouldBeEqual() {
        var settings = GestoSettings(gestureTrigger: .middleButtonDrag, secondGestureTrigger: hold)
        settings.setGestureTrigger(.optionPrimaryButtonDrag)
        #expect(settings.secondGestureTrigger == hold)
        settings.setGestureTrigger(hold)
        #expect(settings.gestureTrigger == hold)
        #expect(settings.secondGestureTrigger == nil)
    }

    @Test func resettingTheFirstToTheSecondTurnsTheSecondOff() {
        var settings = GestoSettings(gestureTrigger: .middleButtonDrag, secondGestureTrigger: .secondaryButtonDrag)
        ResettableSetting.gestureTrigger.reset(in: &settings)
        #expect(settings.gestureTrigger == .secondaryButtonDrag)
        #expect(settings.secondGestureTrigger == nil)
    }

    @Test func resettingTheSecondTurnsItOffAndKeepsTheFirst() {
        var settings = GestoSettings(gestureTrigger: .middleButtonDrag, secondGestureTrigger: hold)
        #expect(ResettableSetting.secondGestureTrigger.isModified(in: settings))
        ResettableSetting.secondGestureTrigger.reset(in: &settings)
        #expect(settings.secondGestureTrigger == nil)
        #expect(settings.gestureTrigger == .middleButtonDrag)
        #expect(!ResettableSetting.secondGestureTrigger.isModified(in: settings))
    }
}
