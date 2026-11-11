/// Platform seam: the permission a `GestureInputSource` needs (macOS: Accessibility).
///
/// A platform without such a permission returns `isGranted == true` and implements the rest
/// as no-ops.
@MainActor
public protocol GestureInputPermission: AnyObject {
    /// Current permission state. Queried only on events, never in a loop.
    var isGranted: Bool { get }
    /// `true` once `requestGrant()` was called on this installation (persisted by the platform layer).
    var hasRequestedGrant: Bool { get }
    /// Shows the platform's own permission prompt, if any, and records that it was shown.
    func requestGrant()
    /// Opens the system settings page where the user grants the permission.
    func openSettings()
    /// Calls `onChange` on the main actor whenever the permission may have changed. Replaces a
    /// previous observer. `onChange` may fire without an actual change.
    func startObserving(_ onChange: @escaping @MainActor () -> Void)
    /// Stops observation and cancels pending callbacks. Idempotent.
    func stopObserving()
}
