import Foundation
import GestoCore
import Testing

@MainActor
@Suite("Quit confirmation settings")
struct GlobalBindingsQuitConfirmationTests {
    private struct Fixture {
        let storage: InMemorySettingsStorage
        let settings: SettingsModel
        let source: FakeGestureCaptureSource
        let model: GlobalBindingsSettingsModel
    }

    private let quit = Gesture(.up, .down, .up, .left)
    private let confirmation = Gesture(.up, .down, .up, .right)

    /// Capture results arrive one main-actor turn after the stroke (see GestureCaptureController).
    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    private func makeFixture(canCapture: Bool = true) -> Fixture {
        let storage = InMemorySettingsStorage()
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        let source = FakeGestureCaptureSource()
        source.canCapture = canCapture
        let controller = GestureCaptureController()
        controller.attach(source)
        let model = GlobalBindingsSettingsModel(settings: settings, defaults: .globalDefaults, capture: controller)
        return Fixture(storage: storage, settings: settings, source: source, model: model)
    }

    @Test func rowShowsDefault() {
        let row = makeFixture().model.quitConfirmationRow
        #expect(row.isEnabled)
        #expect(row.gesture == confirmation)
        #expect(row.gestureText == "↑↓↑→")
    }

    @Test func anchorIsQuitRow() {
        #expect(makeFixture().model.quitConfirmationAnchor == quit)
    }

    @Test func anchorNilWhenQuitRemoved() {
        let f = makeFixture()
        f.model.removeBinding(for: quit)
        #expect(f.model.quitConfirmationAnchor == nil)
    }

    @Test func toggleOffPersists() {
        let f = makeFixture()
        f.model.setQuitConfirmationEnabled(false)
        let reloaded = SettingsModel(store: SettingsStore(storage: f.storage))
        #expect(reloaded.quitConfirmation.isEnabled == false)
    }

    @Test func recordingSetsIsRecording() {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        #expect(f.model.isRecordingQuitConfirmation)
        #expect(f.model.isRecording)
        #expect(f.source.beginCount == 1)
    }

    @Test func acceptedGestureIsSavedWithHint() async {
        let f = makeFixture()
        let saved = Gesture(.up, .left)
        f.model.toggleQuitConfirmationRecording()
        f.source.deliver(.gesture(saved))
        await settle()
        #expect(f.model.quitConfirmationRow.gesture == saved)
        #expect(f.model.quitConfirmationHint == QuitConfirmationHint(
            text: GlobalBindingsSettingsModel.quitConfirmationSavedHint(gesture: saved.description),
            isError: false
        ))
        #expect(!f.model.isRecording)
    }

    @Test func quitGestureIsRefusedWithHint() async {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        f.source.deliver(.gesture(quit))
        await settle()
        #expect(f.model.quitConfirmationRow.gesture == confirmation)
        #expect(f.model.quitConfirmationHint == QuitConfirmationHint(
            text: GlobalBindingsSettingsModel.quitConfirmationSameAsQuitHint(gesture: quit.description),
            isError: true
        ))
    }

    @Test func clickOverflowInterruptedHints() async {
        let cases: [(GestureCapture, String)] = [
            (.click, GlobalBindingsSettingsModel.noGestureHint(for: .secondaryButtonDrag)),
            (.overflow, GlobalBindingsSettingsModel.tooManyHint),
            (.interrupted, GlobalBindingsSettingsModel.interruptedHint),
        ]
        for (result, text) in cases {
            let f = makeFixture()
            f.model.toggleQuitConfirmationRecording()
            f.source.deliver(result)
            await settle()
            #expect(f.model.quitConfirmationHint == QuitConfirmationHint(text: text, isError: true))
            #expect(f.model.quitConfirmationRow.gesture == confirmation)
        }
    }

    @Test func recordWhileDisabledDoesNothing() {
        let f = makeFixture()
        f.model.setQuitConfirmationEnabled(false)
        f.model.toggleQuitConfirmationRecording()
        #expect(!f.model.isRecording)
        #expect(f.source.beginCount == 0)
    }

    @Test func unavailableCaptureShowsHint() {
        let f = makeFixture(canCapture: false)
        f.model.toggleQuitConfirmationRecording()
        #expect(!f.model.isRecording)
        #expect(f.model.quitConfirmationHint == QuitConfirmationHint(
            text: GlobalBindingsSettingsModel.unavailableHint,
            isError: true
        ))
    }

    @Test func cancelRecordingStopsConfirmationRecording() {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        f.model.cancelRecording()
        #expect(!f.model.isRecording)
        #expect(f.model.quitConfirmationHint == nil)
        #expect(f.source.cancelCount == 1)
    }

    @Test func startingRowRecordingCancelsConfirmationRecording() {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        f.model.toggleRecording(for: .row(Gesture(.left)))
        #expect(!f.model.isRecordingQuitConfirmation)
        #expect(f.model.recordingTarget == .row(Gesture(.left)))
    }

    @Test func staleCaptureAfterCancelIsIgnored() async {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        f.model.cancelRecording()
        f.source.deliver(.gesture(Gesture(.up, .left)))
        await settle()
        #expect(f.model.quitConfirmationRow.gesture == confirmation)
        #expect(f.model.quitConfirmationHint == nil)
    }

    @Test func rowEditsBlockedWhileRecordingConfirmation() {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        f.model.setAction(.builtIn(.redo), for: Gesture(.left))
        #expect(f.settings.settings.globalBindings(defaults: .globalDefaults).action(for: Gesture(.left)) == .builtIn(.back))
    }

    @Test func quitConfirmationPassThroughPersists() {
        let f = makeFixture()
        f.settings.setQuitConfirmationEnabled(false)
        #expect(SettingsModel(store: SettingsStore(storage: f.storage)).quitConfirmation.isEnabled == false)
        #expect(f.settings.setQuitConfirmationGesture(quit, defaults: .globalDefaults) == .sameAsQuitGesture(quit))
    }

    @Test func reTogglingConfirmationRecordingCancelsIt() {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        #expect(f.model.isRecordingQuitConfirmation)
        f.model.toggleQuitConfirmationRecording()
        #expect(!f.model.isRecordingQuitConfirmation)
        #expect(f.source.cancelCount == 1)
    }

    @Test func startingConfirmationRecordingCancelsRowRecording() {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(Gesture(.left)))
        #expect(f.model.recordingTarget == .row(Gesture(.left)))
        f.model.toggleQuitConfirmationRecording()
        #expect(f.model.recordingTarget == nil)
        #expect(f.model.isRecordingQuitConfirmation)
    }

    @Test func recordingGestureOfOtherActionSavesWithoutDuplicatePrompt() async {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        f.source.deliver(.gesture(Gesture(.left)))
        await settle()
        #expect(f.model.quitConfirmationRow.gesture == Gesture(.left))
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.model.quitConfirmationHint == QuitConfirmationHint(
            text: GlobalBindingsSettingsModel.quitConfirmationSavedHint(gesture: "←"),
            isError: false
        ))
    }

    @Test func setQuitConfirmationEnabledClearsHint() async {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        f.source.deliver(.gesture(quit))
        await settle()
        #expect(f.model.quitConfirmationHint != nil)
        f.model.setQuitConfirmationEnabled(false)
        #expect(f.model.quitConfirmationHint == nil)
    }

    @Test func allOtherRowEditsBlockedWhileRecordingConfirmation() {
        let f = makeFixture()
        f.model.toggleQuitConfirmationRecording()
        f.model.removeBinding(for: Gesture(.left))
        f.model.resetBinding(for: Gesture(.left))
        f.model.resetAll()
        f.model.setQuitConfirmationEnabled(false)
        #expect(f.settings.settings.globalReference(for: Gesture(.left), defaults: .globalDefaults) == .builtIn(.back))
        #expect(f.settings.quitConfirmation.isEnabled)
    }

    @Test func bindingQuitAppToConfirmationGestureIsRejected() {
        let f = makeFixture()
        f.model.setAction(.builtIn(.quitApp), for: confirmation)
        #expect(f.settings.settings.globalReference(for: confirmation, defaults: .globalDefaults) == nil)
        #expect(f.model.hint == GlobalBindingsSettingsModel.Hint(
            target: .row(confirmation),
            text: GlobalBindingsSettingsModel.quitGestureSameAsConfirmationHint(gesture: confirmation.description),
            isError: true
        ))
    }

    @Test("a reset that moves the confirmation gesture says so")
    func resetThatMovesConfirmationSaysSo() {
        let f = makeFixture()
        f.model.removeBinding(for: quit)
        #expect(f.settings.setQuitConfirmationGesture(quit, defaults: .globalDefaults) == nil)
        f.model.resetBinding(for: quit)
        #expect(f.settings.quitConfirmation.gesture == QuitConfirmation.defaultGesture)
        #expect(f.model.quitConfirmationHint == QuitConfirmationHint(
            text: GlobalBindingsSettingsModel.quitConfirmationMovedHint(gesture: QuitConfirmation.defaultGesture.description),
            isError: false
        ))
    }

    @Test("a reset that leaves the confirmation alone shows no hint")
    func resetWithoutCollisionShowsNoHint() {
        let f = makeFixture()
        f.model.resetBinding(for: Gesture(.left))
        #expect(f.model.quitConfirmationHint == nil)
    }

    @Test("a reset that switches the confirmation off says so")
    func resetThatDisablesConfirmationSaysSo() {
        let f = makeFixture()
        f.model.removeBinding(for: quit)
        #expect(f.settings.setQuitConfirmationGesture(quit, defaults: .globalDefaults) == nil)
        f.settings.setGlobalBinding(.builtIn(.quitApp), for: QuitConfirmation.defaultGesture, defaults: .globalDefaults)
        f.model.resetBinding(for: quit)
        #expect(f.settings.quitConfirmation.isEnabled == false)
        #expect(f.model.quitConfirmationHint == QuitConfirmationHint(
            text: GlobalBindingsSettingsModel.quitConfirmationDisabledHint,
            isError: false
        ))
    }
}
