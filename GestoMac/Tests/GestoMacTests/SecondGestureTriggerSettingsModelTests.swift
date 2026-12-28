import Foundation
import GestoCore
import Testing

/// Hands the recorder's inputs to the last installed handler (issue #377).
@MainActor
private final class RecorderInput {
    private var handler: (@MainActor (TriggerRecorder.Input) -> Bool)?

    var driver: TriggerRecorderDriver {
        TriggerRecorderDriver(
            install: { handler in
                self.handler = handler
                return NSObject()
            },
            remove: { _ in self.handler = nil }
        )
    }

    func send(_ input: TriggerRecorder.Input) -> Bool { handler?(input) ?? false }
}

/// The two trigger rows of the General tab (issue #377).
@MainActor
@Suite("Second gesture trigger settings")
struct SecondGestureTriggerSettingsModelTests {
    private typealias Choice = GestureTriggerSettingsModel.Choice

    private func makeRows() -> (rows: GestureTriggerRows, settings: SettingsModel, input: RecorderInput) {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let input = RecorderInput()
        return (GestureTriggerRows(settings: settings, driver: input.driver), settings, input)
    }

    @Test func theSecondTriggerIsOffByDefault() {
        let (rows, _, _) = makeRows()
        #expect(rows.second.choice == .off)
        #expect(rows.second.trigger == nil)
        #expect(rows.second.warnings.isEmpty)
        #expect(rows.second.overlapWarning == nil)
    }

    @Test func optionsListOffOnlyInTheSecondRow() {
        let (rows, _, _) = makeRows()
        let presets = GestureTrigger.macPresets.map(Choice.preset)
        #expect(rows.first.options == presets + [.custom])
        #expect(rows.second.options == [.off] + presets + [.custom])
    }

    @Test func choosingAndSwitchingOff() {
        let (rows, settings, _) = makeRows()
        rows.second.choice = .preset(.controlOptionHold)
        #expect(settings.secondGestureTrigger == .controlOptionHold)
        #expect(settings.gestureTrigger == .secondaryButtonDrag)
        #expect(rows.second.choice == .preset(.controlOptionHold))
        #expect(rows.second.overlapWarning == nil)
        rows.second.choice = .off
        #expect(settings.secondGestureTrigger == nil)
    }

    @Test func thePresetOfTheOtherRowIsUnavailable() {
        let (rows, settings, _) = makeRows()
        #expect(rows.second.isUnavailable(.preset(.secondaryButtonDrag)))
        rows.second.choice = .preset(.secondaryButtonDrag)
        #expect(settings.secondGestureTrigger == nil)
        rows.second.choice = .preset(.controlOptionHold)
        #expect(rows.first.isUnavailable(.preset(.controlOptionHold)))
        rows.first.choice = .preset(.controlOptionHold)
        #expect(settings.gestureTrigger == .secondaryButtonDrag)
        #expect(!rows.first.isUnavailable(.custom))
        #expect(rows.first.isUnavailable(.off))
    }

    @Test func aDuplicateRecordingIsRefusedInBothRows() {
        let (rows, settings, input) = makeRows()
        rows.second.choice = .custom
        #expect(input.send(.pointerDown(.secondary, modifiers: [])))
        #expect(!rows.second.isRecording)
        #expect(rows.second.hint == GestureTriggerSettingsModel.duplicateHint)
        #expect(settings.secondGestureTrigger == nil)

        rows.second.choice = .preset(.middleButtonDrag)
        #expect(rows.second.hint == nil)
        rows.first.choice = .custom
        #expect(input.send(.pointerDown(.middle, modifiers: [])))
        #expect(rows.first.hint == GestureTriggerSettingsModel.duplicateHint)
        #expect(settings.gestureTrigger == .secondaryButtonDrag)
        rows.first.endInteraction()
        #expect(rows.first.hint == nil)
        rows.first.startRecording()
        rows.first.endInteraction()
        #expect(!rows.first.isRecording)
    }

    @Test func aRecordedTriggerIsSavedAsSecond() throws {
        let (rows, settings, input) = makeRows()
        rows.second.choice = .custom
        #expect(rows.second.choice == .custom)
        #expect(input.send(.pointerDown(.other(3), modifiers: [])))
        #expect(settings.secondGestureTrigger == (try #require(GestureTrigger(button: .other(3)))))
        #expect(rows.second.choice == .custom)
    }

    @Test func onlyOneRowRecords() {
        let (rows, _, _) = makeRows()
        rows.first.startRecording()
        rows.second.startRecording()
        #expect(!rows.first.isRecording)
        #expect(rows.second.isRecording)
        rows.first.startRecording()
        #expect(rows.first.isRecording)
        #expect(!rows.second.isRecording)
    }

    @Test func anOverlapWarnsOnceAndBlocksNothing() {
        let (rows, settings, _) = makeRows()
        settings.gestureTrigger = .controlOptionHold
        settings.secondGestureTrigger = GestureTrigger(button: .primary, modifiers: [.control, .option])!
        #expect(settings.secondGestureTrigger != nil)
        #expect(rows.second.overlapWarning == TriggerOverlap.startsEarly.macMessage)
        #expect(rows.first.overlapWarning == nil)
    }

    @Test func escapeKeepsTheOldSecondTrigger() {
        let (rows, settings, input) = makeRows()
        rows.second.choice = .preset(.controlOptionHold)
        rows.second.choice = .custom
        #expect(input.send(.keyDown(nil, modifiers: [], isCancelKey: true)))
        #expect(!rows.second.isRecording)
        #expect(settings.secondGestureTrigger == .controlOptionHold)
    }

    @Test func startingARecordingInTheOtherRowClearsItsOldHint() {
        let (rows, _, input) = makeRows()
        rows.second.choice = .custom
        #expect(input.send(.pointerDown(.secondary, modifiers: [])))
        #expect(rows.second.hint == GestureTriggerSettingsModel.duplicateHint)
        rows.first.choice = .custom
        #expect(rows.second.hint == nil)
        #expect(rows.first.isRecording)
    }

    @Test func resettingTheFirstRowTurnsAnEqualSecondOff() {
        let (rows, settings, _) = makeRows()
        settings.gestureTrigger = .controlOptionHold
        rows.second.choice = .preset(.secondaryButtonDrag)
        #expect(settings.isModified(.secondGestureTrigger))
        settings.reset(.gestureTrigger)
        #expect(settings.gestureTrigger == .secondaryButtonDrag)
        #expect(rows.second.choice == .off)
    }

    @Test func textsInBothLanguages() {
        #expect(GestureTriggerSettingsModel.title(for: .off) == "Aus")
        #expect(GestureTriggerSettingsModel.title(for: .custom) == GestureTrigger.customChoiceTitle)
        #expect(GestureTriggerSettingsModel.title(for: .preset(.controlOptionHold)) == "⌃⌥ halten")
        #expect(GestureTriggerSettingsModel.duplicateHint == "Wird schon als Auslöser verwendet")
        Localization.$override.withValue(.english) {
            #expect(GestureTriggerSettingsModel.title(for: .off) == "Off")
            #expect(GestureTriggerSettingsModel.duplicateHint == "Already used as a trigger")
            #expect(TriggerOverlap.startsEarly.macMessage.hasPrefix("The triggers overlap"))
            #expect(TriggerOverlap.alreadyCovered.macMessage.hasPrefix("The triggers overlap"))
        }
    }
}
