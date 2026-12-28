import AppKit
import GestoCore
import Testing

/// Holds the handler of the recorder's monitor instead of installing a real one (issue #281).
@MainActor
private final class FakeRecorderDriver {
    private(set) var installs = 0
    private(set) var removes = 0
    private var handler: (@MainActor (TriggerRecorder.Input) -> Bool)?

    var driver: TriggerRecorderDriver {
        TriggerRecorderDriver(
            install: { handler in
                self.installs += 1
                self.handler = handler
                return NSObject()
            },
            remove: { _ in
                self.removes += 1
                self.handler = nil
            }
        )
    }

    /// Delivers `input` like the monitor would; `true` if the event is swallowed.
    func send(_ input: TriggerRecorder.Input) -> Bool {
        handler?(input) ?? true
    }
}

@MainActor
@Suite("Gesture trigger recording")
struct GestureTriggerRecordingModelTests {
    private func makeModel(_ trigger: GestureTrigger = .secondaryButtonDrag) -> (GestureTriggerSettingsModel, SettingsModel, FakeRecorderDriver) {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        settings.gestureTrigger = trigger
        let fake = FakeRecorderDriver()
        return (GestureTriggerSettingsModel(settings: settings, driver: fake.driver), settings, fake)
    }

    @Test func choosingCustomStartsRecording() {
        let (model, _, fake) = makeModel()
        model.choice = .custom
        #expect(model.isRecording)
        #expect(fake.installs == 1)
        #expect(model.hint == GestureTriggerSettingsModel.recordingPrompt)
        #expect(model.choice == .custom)
    }

    @Test func recordedTriggerIsSaved() throws {
        let (model, settings, fake) = makeModel()
        model.choice = .custom
        let side = try #require(GestureTrigger(button: .other(3)))
        #expect(fake.send(.pointerDown(.other(3), modifiers: [])))
        #expect(settings.gestureTrigger == side)
        #expect(!model.isRecording)
        #expect(model.hint == nil)
        #expect(fake.removes == 1)
    }

    @Test func rejectionEndsWithHintAndPassesClick() {
        let (model, settings, fake) = makeModel()
        model.choice = .custom
        #expect(!fake.send(.pointerDown(.primary, modifiers: [])))
        #expect(!model.isRecording)
        #expect(model.hint == TriggerRejection.plainPrimaryButton.message)
        #expect(settings.gestureTrigger == .secondaryButtonDrag)
    }

    @Test func escapeCancelsAndKeepsSetting() throws {
        let (model, settings, fake) = makeModel(.middleButtonDrag)
        model.choice = .custom
        let escape = try #require(TriggerKey(code: 53, label: "Esc"))
        #expect(fake.send(.keyDown(escape, modifiers: [], isCancelKey: true)))
        #expect(!model.isRecording)
        #expect(model.hint == nil)
        #expect(settings.gestureTrigger == .middleButtonDrag)
    }

    @Test func choosingPresetSaves() {
        let (model, settings, _) = makeModel()
        model.choice = .preset(.optionPrimaryButtonDrag)
        #expect(settings.gestureTrigger == .optionPrimaryButtonDrag)
        #expect(model.choice == .preset(.optionPrimaryButtonDrag))
        #expect(!model.isRecording)
    }

    @Test func warningsFollowTrigger() {
        let (model, settings, _) = makeModel()
        settings.gestureTrigger = .controlPrimaryButtonDrag
        #expect(model.warnings.contains(TriggerConflict.controlClickIsSecondaryClick.macMessage))
        settings.gestureTrigger = .secondaryButtonDrag
        #expect(model.warnings.isEmpty)
    }

    @Test func recordedPresetSelectsPresetChoice() {
        let (model, _, fake) = makeModel()
        model.choice = .custom
        #expect(fake.send(.pointerDown(.middle, modifiers: [])))
        #expect(model.choice == .preset(.middleButtonDrag))
    }

    @Test func recordedControlOptionSelectsThePreset() {
        let (model, settings, fake) = makeModel()
        model.choice = .custom
        #expect(fake.send(.modifiersChanged([.control, .option])))
        #expect(fake.send(.modifiersChanged([])))
        #expect(settings.gestureTrigger == .controlOptionHold)
        #expect(model.choice == .preset(.controlOptionHold))
    }
}
