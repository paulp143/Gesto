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
    }

    private static func make(_ recorder: Recorder) -> LinuxShortcutActionPerformer {
        LinuxShortcutActionPerformer(
            send: { recorder.strokes.append($0) },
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

    @Test func systemAndActivateAppSendNothing() throws {
        let recorder = Recorder()
        let performer = Self.make(recorder)
        performer.perform(.system(try #require(SystemFunction.allCases.first)))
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
}
