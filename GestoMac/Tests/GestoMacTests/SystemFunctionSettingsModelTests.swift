import Foundation
import GestoCore
import Testing

@MainActor
@Suite("SystemFunctionSettingsModel")
struct SystemFunctionSettingsModelTests {
    private struct Fixture {
        let settings: SettingsModel
        let source: FakeGestureCaptureSource
        let controller: GestureCaptureController
        let model: SystemFunctionSettingsModel
    }

    private func makeFixture(canCapture: Bool = true, stored: [SystemFunction: Gesture] = [:]) -> Fixture {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        for (function, gesture) in stored { settings.setGesture(gesture, for: function) }
        let source = FakeGestureCaptureSource()
        source.canCapture = canCapture
        let controller = GestureCaptureController()
        controller.attach(source)
        let model = SystemFunctionSettingsModel(settings: settings, defaults: .globalDefaults, capture: controller)
        return Fixture(settings: settings, source: source, controller: controller, model: model)
    }

    /// Lets the deferred completion of the capture controller run.
    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    // MARK: - Accepting

    @Test func aFreeGestureIsStoredAndReported() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .volumeUp)
        #expect(f.model.recordingFunction == .volumeUp)
        f.source.deliver(.gesture(Gesture(.up)))
        await settle()
        #expect(f.settings.systemFunctionGestures[.volumeUp] == Gesture(.up))
        #expect(f.model.recordingFunction == nil)
        #expect(f.model.hint == .init(
            function: .volumeUp,
            text: "Gespeichert: ↑ für „Lautstärke erhöhen“.",
            isError: false
        ))
    }

    @Test func recordingTheOwnGestureAgainIsAccepted() async {
        let f = makeFixture(stored: [.volumeUp: Gesture(.up)])
        f.model.toggleRecording(for: .volumeUp)
        f.source.deliver(.gesture(Gesture(.up)))
        await settle()
        #expect(f.model.hint?.isError == false)
        #expect(f.settings.systemFunctionGestures[.volumeUp] == Gesture(.up))
    }

    // MARK: - Rejecting

    @Test func aDefaultGestureIsRejectedWithItsActionName() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .volumeUp)
        f.source.deliver(.gesture(Gesture(.left)))
        await settle()
        #expect(f.settings.systemFunctionGestures.isEmpty)
        #expect(f.model.hint == .init(
            function: .volumeUp,
            text: "← ist bereits belegt mit „Zurück“. Nichts wurde geändert.",
            isError: true
        ))
        #expect(f.model.recordingFunction == nil)
    }

    @Test func theAppMenuGestureIsRejected() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .toggleMute)
        f.source.deliver(.gesture(Gesture(.down)))
        await settle()
        #expect(f.model.hint?.text == "↓ ist bereits belegt mit „App-Menü öffnen“. Nichts wurde geändert.")
        #expect(f.settings.systemFunctionGestures.isEmpty)
    }

    @Test func anotherFunctionsGestureIsRejectedWithItsTitle() async {
        let f = makeFixture(stored: [.volumeUp: Gesture(.up)])
        f.model.toggleRecording(for: .volumeDown)
        f.source.deliver(.gesture(Gesture(.up)))
        await settle()
        #expect(f.model.hint?.text == "↑ ist bereits belegt mit „Lautstärke erhöhen“. Nichts wurde geändert.")
        #expect(f.settings.systemFunctionGestures[.volumeDown] == nil)
    }

    @Test func aClickGivesTheNoGestureHint() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .missionControl)
        f.source.deliver(.click)
        await settle()
        #expect(f.model.hint == .init(function: .missionControl, text: SystemFunctionSettingsModel.noGestureHint, isError: true))
        #expect(f.settings.systemFunctionGestures.isEmpty)
    }

    @Test func anOverflowGivesTheTooManyHint() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .missionControl)
        f.source.deliver(.overflow)
        await settle()
        #expect(f.model.hint?.text == SystemFunctionSettingsModel.tooManyHint)
    }

    @Test func anInterruptionGivesTheInterruptedHint() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .brightnessUp)
        f.source.deliver(.interrupted)
        await settle()
        #expect(f.model.hint?.text == SystemFunctionSettingsModel.interruptedHint)
        #expect(f.model.recordingFunction == nil)
    }

    @Test func aStoppedTapGivesTheUnavailableHintAndNothingRecords() {
        let f = makeFixture(canCapture: false)
        f.model.toggleRecording(for: .volumeUp)
        #expect(f.model.recordingFunction == nil)
        #expect(f.model.hint == .init(function: .volumeUp, text: SystemFunctionSettingsModel.unavailableHint, isError: true))
        #expect(f.source.beginCount == 0)
    }

    // MARK: - Cancelling

    @Test func togglingTheRecordingFunctionAgainCancels() {
        let f = makeFixture()
        f.model.toggleRecording(for: .volumeUp)
        f.model.toggleRecording(for: .volumeUp)
        #expect(f.model.recordingFunction == nil)
        #expect(f.source.cancelCount == 1)
        #expect(!f.source.isCapturing)
    }

    @Test func aResultAfterACancelIsIgnored() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .volumeUp)
        f.source.deliver(.gesture(Gesture(.up)))
        // The user cancels before the deferred result is handled.
        f.model.cancelRecording()
        await settle()
        #expect(f.settings.systemFunctionGestures.isEmpty)
        #expect(f.model.hint == nil)
    }

    @Test func aResultOfAnOlderSessionIsIgnored() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .volumeUp)
        f.source.deliver(.gesture(Gesture(.up)))
        // Another recording starts before the first result is handled.
        f.model.cancelRecording()
        f.model.toggleRecording(for: .volumeDown)
        await settle()
        #expect(f.settings.systemFunctionGestures.isEmpty)
        #expect(f.model.recordingFunction == .volumeDown)
    }

    @Test func cancellingWithoutARecordingDoesNothing() {
        let f = makeFixture()
        f.model.cancelRecording()
        #expect(f.source.cancelCount == 0)
    }

    // MARK: - Clearing and shadowing

    @Test func clearingUnbindsTheFunctionAndItsHint() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .volumeUp)
        f.source.deliver(.gesture(Gesture(.up)))
        await settle()
        f.model.clearGesture(for: .volumeUp)
        #expect(f.model.gesture(for: .volumeUp) == nil)
        #expect(f.model.hint == nil)
    }

    @Test func aStoredGestureThatADefaultHidesIsReported() {
        // Hand-edited or from a later version: ← is bound to "Zurück", so the stored gesture never fires.
        let f = makeFixture(stored: [.volumeUp: Gesture(.left)])
        #expect(f.model.shadowingTitle(for: .volumeUp) == "Zurück")
    }

    @Test func anEffectiveGestureIsNotShadowed() {
        let f = makeFixture(stored: [.volumeUp: Gesture(.up)])
        #expect(f.model.shadowingTitle(for: .volumeUp) == nil)
        #expect(f.model.shadowingTitle(for: .volumeDown) == nil)
    }

    @Test func aDuplicateBetweenFunctionsNamesTheWinner() {
        let f = makeFixture(stored: [.volumeUp: Gesture(.up), .volumeDown: Gesture(.up)])
        #expect(f.model.shadowingTitle(for: .volumeDown) == "Lautstärke erhöhen")
        #expect(f.model.shadowingTitle(for: .volumeUp) == nil)
    }

    @Test func theSettingsModelWritesThroughAndFiresOnChange() {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        var fired = 0
        settings.onChange = { _ in fired += 1 }
        settings.setGesture(Gesture(.up), for: .volumeUp)
        #expect(settings.systemFunctionGestures == [.volumeUp: Gesture(.up)])
        #expect(fired == 1)
        settings.setGesture(Gesture(.up), for: .volumeUp)
        #expect(fired == 1)
    }

    @Test func theStoredGesturesSurviveARestart() {
        let storage = InMemorySettingsStorage()
        SettingsModel(store: SettingsStore(storage: storage)).setGesture(Gesture(.up, .down, .up), for: .missionControl)
        let reopened = SettingsModel(store: SettingsStore(storage: storage))
        #expect(reopened.systemFunctionGestures[.missionControl] == Gesture(.up, .down, .up))
    }
}
