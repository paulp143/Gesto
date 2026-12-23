#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit
import Testing
@testable import GestoLinuxSystem

/// The seam between the daemon and the desktop session. None of these tests needs an X server.
@MainActor
@Suite("Desktop backend")
struct DesktopBackendTests {
    @MainActor
    private final class Recorder {
        var events: [String] = []

        var handlers: DesktopEvents {
            DesktopEvents(
                appChanged: { self.events.append("app:\($0 ?? "none")") },
                windowChanged: { self.events.append("window:\($0.id)") },
                layoutChanged: { self.events.append("layout") },
                keyInput: { _ in self.events.append("key") },
                capabilitiesChanged: { self.events.append("capabilities") },
                triggerUnavailable: { self.events.append("trigger unavailable") },
                probeChanged: { _ in self.events.append("probe") },
                keyStrokeCancelled: { self.events.append("key stroke cancelled") },
                sessionEnded: { self.events.append("session ended") },
                overlayReply: { _ in self.events.append("overlay reply") },
                overlayReadinessChanged: { _ in self.events.append("overlay readiness") }
            )
        }
    }

    /// The answer of a modifier query and whether `whenReleased` ran, both right after the call.
    private func answers(of desktop: any DesktopBackend) -> (held: Bool?, released: Bool) {
        var held: Bool?
        var released = false
        desktop.modifiersHeld { held = $0 }
        desktop.whenReleased([.option]) { released = true }
        return (held, released)
    }

    private func expectNothingKnown(_ desktop: any DesktopBackend) {
        #expect(desktop.activeWindow() == nil)
        #expect(desktop.keyboardLayout() == nil)
        let answer = answers(of: desktop)
        #expect(answer.held == true)
        #expect(answer.released)
        #expect(!desktop.replayTriggerKey())
        #expect(desktop.triggerAvailability == .available([]))
        // Neither of these draws anything itself: the agent does.
        desktop.sendOverlay(.hudShow)
    }

    @Test func aPlainDesktopKnowsNothingAndNeverWaits() {
        let recorder = Recorder()
        let desktop = PlainDesktop()
        desktop.start(recorder.handlers)
        desktop.useTrigger(.optionPrimaryButtonDrag)
        desktop.suspendTrigger()
        desktop.resumeTrigger()
        desktop.strokePressed()
        expectNothingKnown(desktop)
        desktop.stop()
        #expect(recorder.events.isEmpty)
    }

    @Test func anX11DesktopThatNeverStartedFailsClosed() {
        let desktop = X11Desktop(log: { _ in }, dumpsWMClass: false)
        desktop.useTrigger(.optionPrimaryButtonDrag)
        desktop.strokePressed()
        expectNothingKnown(desktop)
        desktop.stop()
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["DISPLAY"] == nil, "only meaningful without a display"))
    func anX11DesktopWithoutAnXServerStaysUsable() {
        let recorder = Recorder()
        let desktop = X11Desktop(log: { _ in }, dumpsWMClass: false)
        desktop.start(recorder.handlers)
        expectNothingKnown(desktop)
        desktop.stop()
        desktop.stop()
        expectNothingKnown(desktop)
        #expect(recorder.events.isEmpty)
    }

    /// The daemon must end with the X session, or the next login's autostart finds it "already running".
    @Test func aLostXConnectionEndsTheSession() {
        let recorder = Recorder()
        let desktop = X11Desktop(log: { _ in }, dumpsWMClass: false)
        let observer = X11DesktopObserver(log: { _ in })
        desktop.wire(observer, to: recorder.handlers)
        observer.handleConnectionLoss()
        #expect(recorder.events == ["session ended"])
    }

    /// A shortcut meant for one window must not arrive in another that got the focus while the modifiers were held.
    @Test func anotherWindowDropsTheActionsThatWaitUnderX11() {
        let recorder = Recorder()
        let desktop = X11Desktop(log: { _ in }, dumpsWMClass: false)
        let keys = X11TriggerKeySource(log: { _ in }, onInput: { _ in }, onUnavailable: {})
        desktop.keys = keys
        let observer = X11DesktopObserver(log: { _ in })
        desktop.wire(observer, to: recorder.handlers)
        var released = false
        keys.releases.wait(for: [.option], held: [.option]) { released = true }
        observer.onActiveWindowChange?(ActiveWindow(id: 7, appIdentifier: "gedit", isNormal: true))
        keys.releases.modifiersChanged(held: [])
        #expect(!released)
        #expect(recorder.events == ["window:7"])
    }

    /// A block or pause ends the raw key events, but the gesture of a stroke under way then still has to see its
    /// modifiers come up.
    @Test func theRawKeyEventsStayWhileAnActionWaits() {
        func needs(available: Bool = true, suspended: Bool, modifiers: Bool = true, waiting: Bool) -> Bool {
            X11TriggerKeySource.needsRawKeys(
                isAvailable: available, isSuspended: suspended, hasModifiers: modifiers, isWaiting: waiting
            )
        }
        #expect(needs(suspended: false, waiting: false))
        #expect(!needs(suspended: true, waiting: false))
        #expect(needs(suspended: true, waiting: true))
        #expect(!needs(available: false, suspended: false, waiting: true))
        #expect(!needs(suspended: false, modifiers: false, waiting: false))
    }

    @Test func onlyAnX11SessionGetsTheX11Desktop() {
        let log: @Sendable (String) -> Void = { _ in }
        #expect(DaemonApp.makeDesktop(for: .x11, log: log, dumpsWMClass: false) is X11Desktop)
        #expect(DaemonApp.makeDesktop(for: .wayland, log: log, dumpsWMClass: false) is PlainDesktop)
        #expect(DaemonApp.makeDesktop(for: .unknown, log: log, dumpsWMClass: false) is PlainDesktop)
        #expect(DaemonApp.makeDesktop(for: .gnomeWayland, log: log, dumpsWMClass: false) is GnomeDesktop)
    }
}
#endif
