/// Platform seam: a system-wide pointer hook that drives a `StrokeTracker` and delivers
/// recognized gestures on the main actor.
///
/// macOS implements it with a CGEventTap; a later Windows layer with a low-level mouse hook.
@MainActor
public protocol GestureInputSource: AnyObject {
    /// `true` while the hook is installed.
    var isRunning: Bool { get }
    /// Installs the hook. Idempotent; may be called again after a failure (e.g. once the user
    /// granted the required permission).
    func start() throws(GestureInputError)
    /// Removes the hook and discards an active stroke. Idempotent.
    func stop()
}

/// Errors of `GestureInputSource`.
public enum GestureInputError: Error, Sendable, Equatable {
    /// The system refused the hook. On macOS this typically means the Accessibility
    /// permission is missing.
    case eventHookUnavailable
}
