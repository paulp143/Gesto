#if os(Linux)
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// A session without desktop integration (Wayland, unknown): no active window, so the global bindings apply, and
/// no trigger keys.
@MainActor
final class PlainDesktop: DesktopBackend {
    func start(_ events: DesktopEvents) {}
    func stop() {}
    func activeWindow() -> ActiveWindow? { nil }
    func keyboardLayout() -> DesktopKeyboardLayout? { nil }
    func modifiersHeld(_ completion: @escaping @MainActor (Bool) -> Void) { completion(true) }
    var triggerAvailability: TriggerAvailability { .available([]) }
    func sendOverlay(_ message: DaemonToAgent) {}
    func useTrigger(_ trigger: GestureTrigger) {}
    func suspendTrigger() {}
    func resumeTrigger() {}
    func strokePressed() {}
    func strokeEnded() {}
    func whenReleased(_ modifiers: PointerModifiers, _ action: @escaping @MainActor () -> Void) { action() }
    func replayTriggerKey() -> Bool { false }
}
#endif
