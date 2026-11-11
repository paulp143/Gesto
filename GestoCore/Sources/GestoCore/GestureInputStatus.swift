/// State of the system-wide gesture input as shown to the user.
public enum GestureInputStatus: Sendable, Equatable, CaseIterable {
    /// Not activated yet, or deactivated (app terminating).
    case inactive
    /// The platform permission is missing. No hook is installed.
    case permissionMissing
    /// The hook is installed and gestures are recognized.
    case running
    /// The permission is granted but the hook could not be installed. Retried on the next refresh.
    case unavailable
}
