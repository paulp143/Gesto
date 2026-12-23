#if os(Linux)
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// Handlers the daemon gives a backend at start. One place instead of many optional closures.
struct DesktopEvents {
    /// The app identifier of the active window; `nil` if unknown.
    let appChanged: @MainActor (String?) -> Void
    /// The active window changed, even to another window of the same app.
    let windowChanged: @MainActor (ActiveWindow) -> Void
    let layoutChanged: @MainActor () -> Void
    let keyInput: @MainActor (TriggerKeyInput) -> Void
    /// The triggers the backend can provide changed.
    let capabilitiesChanged: @MainActor () -> Void
    /// The trigger in use cannot run, for example because another program holds its key.
    let triggerUnavailable: @MainActor () -> Void
    /// The connection on which the input reader asks for the modifiers, or `nil` if it is gone. The receiver owns the
    /// descriptor.
    let probeChanged: @MainActor (Int32?) -> Void
    /// The release of a key or modifier trigger will not arrive; its stroke ends without a gesture.
    let keyStrokeCancelled: @MainActor () -> Void
    /// The graphical session is over; the daemon must end with it.
    let sessionEnded: @MainActor () -> Void
    /// An answer of the shell that draws; the same handler the agent's replies use.
    let overlayReply: @MainActor (AgentToDaemon) -> Void
    /// What the shell can draw changed.
    let overlayReadinessChanged: @MainActor (OverlayRouter.Readiness) -> Void
}

struct DesktopKeyboardLayout: Equatable {
    /// The layouts of the session, the first one active; empty if unknown.
    let names: [String]
    /// Variant of the first layout, `""` if it has none, `nil` if unknown.
    let variant: String?
}

/// What the daemon needs from the desktop session, beyond the input devices: the active window, the keyboard
/// layout, the held modifiers and the trigger keys.
@MainActor
protocol DesktopBackend: AnyObject {
    func start(_ events: DesktopEvents)
    func stop()
    /// Asked right before something is sent into a window, so it reads the window as it is now.
    func activeWindow() -> ActiveWindow?
    func keyboardLayout() -> DesktopKeyboardLayout?
    /// `true` also when the state is unknown. The completion is called exactly once, at once or later: if the
    /// connection breaks or `stop` is called while the answer is open, it is called with `true`.
    func modifiersHeld(_ completion: @escaping @MainActor (Bool) -> Void)
    /// Which triggers beyond a plain mouse button work right now.
    var triggerAvailability: TriggerAvailability { get }
    /// Sends a drawing or menu message to the shell. A backend without one ignores it.
    func sendOverlay(_ message: DaemonToAgent)
    func useTrigger(_ trigger: GestureTrigger)
    func suspendTrigger()
    func resumeTrigger()
    /// The trigger was pressed again. Waiting actions neither run nor go: a modifier is still held.
    func strokePressed()
    /// The stroke ended, with a gesture or without: a backend whose wait the press ended waits again.
    func strokeEnded()
    /// Runs `action` once `modifiers` are up, at most once, after the actions that already wait. If the connection
    /// breaks while it waits, the actions are dropped: nothing may be sent without knowing that the modifiers are up.
    func whenReleased(_ modifiers: PointerModifiers, _ action: @escaping @MainActor () -> Void)
    /// `false`: the daemon replays the key itself through uinput.
    func replayTriggerKey() -> Bool
}
#endif
