import GestoCore
import Testing
@testable import GestoLinuxKit

@MainActor
@Suite("LinuxShortcutActionPerformer")
struct LinuxShortcutActionPerformerTests {
    /// Collects what the performer sends and logs.
    private final class Recorder {
        var strokes: [LinuxKeyStroke] = []
        var messages: [String] = []
        var settingsOpened = 0
        var sendFailures = 0
        /// Result of every `send`; `false` simulates a failed keyboard write.
        var sendSucceeds = true
    }

    private static func make(_ recorder: Recorder) -> LinuxShortcutActionPerformer {
        LinuxShortcutActionPerformer(
            send: { recorder.strokes.append($0); return recorder.sendSucceeds },
            openGestoSettings: { recorder.settingsOpened += 1 },
            onSendFailure: { recorder.sendFailures += 1 },
            log: { recorder.messages.append($0) }
        )
    }

    private static func ctrl(_ key: Character) -> LinuxKeyStroke {
        LinuxKeyStroke(KeyCombination(key: key, modifiers: .control)!)!
    }

    @Test func closeWindowSendsCtrlW() {
        let recorder = Recorder()
        Self.make(recorder).perform(.builtIn(.closeWindow))
        #expect(recorder.strokes == [Self.ctrl("w")])
    }

    @Test func openSettingsSendsNothingAndLogs() {
        let recorder = Recorder()
        Self.make(recorder).perform(.builtIn(.openSettings))
        #expect(recorder.strokes.isEmpty)
        #expect(recorder.messages.count == 1)
    }

    @Test func customCommandRSendsCtrlR() throws {
        let recorder = Recorder()
        let keys = try #require(KeyCombination(key: "r", modifiers: .command))
        Self.make(recorder).perform(.custom(CustomAction(title: "Reload", keys: keys)))
        #expect(recorder.strokes == [Self.ctrl("r")])
    }

    /// Mission Control has no Linux key; volume and brightness do since issue #168 (see `volumeUpSendsRawKey`).
    @Test func systemAndActivateAppSendNothing() throws {
        let recorder = Recorder()
        let performer = Self.make(recorder)
        performer.perform(.system(.missionControl))
        performer.perform(.activateApp(try #require(LauncherApp(bundleIdentifier: "org.example.app", name: "Example"))))
        #expect(recorder.strokes.isEmpty)
        #expect(recorder.messages.count == 2)
    }

    @Test func dispatcherSendsCtrlWForLeftRight() {
        let recorder = Recorder()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: Self.make(recorder))
        _ = dispatcher.dispatch(Gesture(.left, .right))
        #expect(recorder.strokes == [Self.ctrl("w")])
    }

    /// ↓→ is "hide app" since #163, which has no Linux shortcut, so nothing is sent.
    @Test func dispatcherSendsNothingForDownRight() {
        let recorder = Recorder()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: Self.make(recorder))
        _ = dispatcher.dispatch(Gesture(.down, .right))
        #expect(recorder.strokes.isEmpty)
    }

    @Test func quitGestureWaitsForConfirmationAndSendsNothing() {
        let recorder = Recorder()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: Self.make(recorder))
        let resolution = dispatcher.dispatch(Gesture(.up, .down, .up, .left))
        // The resolution carries the confirmation gesture (↑↓↑→), not the quit gesture itself.
        #expect(resolution == .awaitingConfirmation(QuitConfirmation.defaultGesture))
        #expect(recorder.strokes.isEmpty)
    }
    @Test func germanLayoutSendsKeyYForUndo() {
        let recorder = Recorder()
        let performer = Self.make(recorder)
        performer.layout = .german
        performer.perform(.builtIn(.undo))
        #expect(recorder.strokes.map(\.key) == [21])
        #expect(recorder.strokes.first?.modifiers == [LinuxKeyCode.leftCtrl])
    }

    @Test func volumeUpSendsRawKey() {
        let recorder = Recorder()
        Self.make(recorder).perform(.system(.volumeUp))
        #expect(recorder.strokes == [LinuxKeyStroke(rawKey: LinuxKeyCode.volumeUp)])
    }

    @Test func missionControlOnlyLogs() {
        let recorder = Recorder()
        Self.make(recorder).perform(.system(.missionControl))
        #expect(recorder.strokes.isEmpty)
        #expect(recorder.messages.count == 1)
    }

    @Test func openGestoSettingsCallsClosure() {
        let recorder = Recorder()
        Self.make(recorder).perform(.builtIn(.openGestoSettings))
        #expect(recorder.settingsOpened == 1)
        #expect(recorder.strokes.isEmpty)
    }

    @Test func failedSendCallsOnSendFailure() {
        let recorder = Recorder()
        recorder.sendSucceeds = false
        Self.make(recorder).perform(.builtIn(.copy))
        #expect(recorder.sendFailures == 1)
    }

    @Test func successfulSendDoesNotCallOnSendFailure() {
        let recorder = Recorder()
        Self.make(recorder).perform(.builtIn(.copy))
        #expect(recorder.strokes.count == 1)
        #expect(recorder.sendFailures == 0)
    }
}
