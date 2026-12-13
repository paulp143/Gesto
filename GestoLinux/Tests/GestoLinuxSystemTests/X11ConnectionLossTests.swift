#if os(Linux)
import Foundation
import Testing
@testable import GestoLinuxSystem

/// The X session ended (logout or a crashed server): the observer reports "no app" first, so the global
/// bindings apply, and then the loss itself, once. The daemon ends on it (commit "Stop the daemon when the
/// X session ends"); without that a daemon from the old session kept the lock and the next login's
/// autostart found "Gesto is already running" while the agent was gone. No X server is needed here.
@MainActor
@Suite("X11 connection loss")
struct X11ConnectionLossTests {
    @MainActor
    private final class Recorder {
        var events: [String] = []
    }

    private static func observer(activeApp: String?, recorder: Recorder) -> X11DesktopObserver {
        let observer = X11DesktopObserver(log: { _ in })
        observer.currentAppIdentifier = activeApp
        observer.onChange = { recorder.events.append("app:\($0 ?? "none")") }
        observer.onConnectionLost = { recorder.events.append("lost") }
        return observer
    }

    /// Without an X connection nothing is known, so the search menu must not type (issue #230).
    @Test func withoutAConnectionModifiersCountAsHeldAndThereIsNoWindow() {
        let observer = X11DesktopObserver(log: { _ in })
        #expect(observer.modifierKeysHeld())
        #expect(observer.readActiveWindowNow() == nil)
    }

    @Test func lossReportsNoAppThenTheLossExactlyOnce() {
        let recorder = Recorder()
        let observer = Self.observer(activeApp: "firefox", recorder: recorder)
        observer.handleConnectionLoss()
        observer.handleConnectionLoss()
        #expect(recorder.events == ["app:none", "lost"])
        #expect(observer.currentAppIdentifier == nil)
    }

    @Test func lossWithoutAnActiveAppOnlyReportsTheLoss() {
        let recorder = Recorder()
        let observer = Self.observer(activeApp: nil, recorder: recorder)
        observer.handleConnectionLoss()
        #expect(recorder.events == ["lost"])
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["DISPLAY"] == nil, "only meaningful without a display"))
    func modifierProbeWithoutDisplayIsNil() {
        #expect(X11ModifierProbe.connect() == nil)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["DISPLAY"] == nil, "only meaningful without a display"))
    @MainActor
    func keySourceWithoutDisplayDoesNotStart() {
        let source = X11TriggerKeySource(log: { _ in }, onInput: { _ in }, onUnavailable: {})
        #expect(!source.start())
        #expect(!source.isAvailable)
    }
}
#endif
