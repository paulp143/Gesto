#if os(Linux)
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// The X11 session: the active window and the layout come from `X11DesktopObserver`, the trigger keys from
/// `X11TriggerKeySource`. Each has its own X connection and either may be missing.
@MainActor
final class X11Desktop: DesktopBackend {
    private let log: @Sendable (String) -> Void
    /// `--print-active-app`.
    private let dumpsWMClass: Bool
    /// Follows the active window and the XKB layout (issues #169, #170). `nil` before `start` or without an X server.
    private var observer: X11DesktopObserver?
    /// Trigger keys (issue #282). `nil` before `start` or without XInput 2.2.
    var keys: X11TriggerKeySource?

    init(log: @escaping @Sendable (String) -> Void, dumpsWMClass: Bool) {
        self.log = log
        self.dumpsWMClass = dumpsWMClass
    }

    func start(_ events: DesktopEvents) {
        let observer = X11DesktopObserver(log: log)
        observer.dumpsWMClass = dumpsWMClass
        wire(observer, to: events)
        // Set before the start: it already reports the layout and the active app.
        self.observer = observer
        // The first call carries the active app at start; later calls only actual changes.
        if !observer.start(onChange: events.appChanged) { self.observer = nil }
        let keys = X11TriggerKeySource(log: log, onInput: events.keyInput, onUnavailable: events.triggerUnavailable)
        if keys.start() { self.keys = keys }
    }

    /// Hands the observer's reports other than the active app to the daemon.
    func wire(_ observer: X11DesktopObserver, to events: DesktopEvents) {
        let log = self.log
        observer.onKeyboardLayoutChange = { _ in events.layoutChanged() }
        observer.onActiveWindowChange = { [weak self] window in
            // A waiting action was meant for the window before. An action that changes the window itself does not
            // lose the ones after it: they all run in one go, before this report arrives.
            self?.keys?.dropActions()
            events.windowChanged(window)
        }
        // The X session is over (logout or a crashed server): the agent and the windows are gone, and a
        // daemon left running would make the next login's autostart report "already running".
        observer.onConnectionLost = {
            log("the X session ended; stopping")
            events.sessionEnded()
        }
    }

    func stop() {
        observer?.stop()
        keys?.stop()
    }

    func activeWindow() -> ActiveWindow? {
        observer?.readActiveWindowNow()
    }

    func keyboardLayout() -> DesktopKeyboardLayout? {
        guard let observer else { return nil }
        return DesktopKeyboardLayout(names: observer.keyboardLayoutNames, variant: observer.keyboardVariantName)
    }

    func modifiersHeld(_ completion: @escaping @MainActor (Bool) -> Void) {
        completion(observer?.modifierKeysHeld() ?? true)
    }

    /// Both kinds need XInput 2.2: without it the modifiers of a button trigger cannot be followed either.
    var triggerAvailability: TriggerAvailability {
        .available(keys?.isAvailable == true ? [.modifiedButtons, .keys] : [])
    }

    /// Under X11 the agent draws.
    func sendOverlay(_ message: DaemonToAgent) {}

    func useTrigger(_ trigger: GestureTrigger) {
        keys?.configure(trigger)
    }

    func suspendTrigger() {
        keys?.suspend()
    }

    func resumeTrigger() {
        keys?.resume()
    }

    /// The waiting actions stay waiting: the modifiers are still held, and X would merge them with the keys sent.
    func strokePressed() {}

    /// The wait goes on across strokes: it follows the raw key events.
    func strokeEnded() {}

    func whenReleased(_ modifiers: PointerModifiers, _ action: @escaping @MainActor () -> Void) {
        guard let keys else {
            action()
            return
        }
        keys.waitForRelease(of: modifiers, then: action)
    }

    func replayTriggerKey() -> Bool {
        false
    }
}
#endif
