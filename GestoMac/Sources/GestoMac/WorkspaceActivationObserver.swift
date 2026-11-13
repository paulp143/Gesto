import AppKit

/// Reports the bundle identifier of every newly activated app (`NSWorkspace.didActivateApplicationNotification`).
/// Event-driven; no polling (issue #12).
@MainActor
final class WorkspaceActivationObserver {
    private let center: NotificationCenter
    private var token: (any NSObjectProtocol)?

    /// Registers immediately. `onActivate` receives `nil` if the app has no bundle identifier.
    /// `queue` is `.main` in the app; tests pass `nil` for synchronous delivery.
    init(
        center: NotificationCenter = NSWorkspace.shared.notificationCenter,
        queue: OperationQueue? = .main,
        onActivate: @escaping @MainActor @Sendable (String?) -> Void
    ) {
        self.center = center
        token = center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: queue
        ) { notification in
            // Only the identifier, a Sendable String, crosses into the main-actor closure.
            let identifier = Self.bundleIdentifier(from: notification)
            MainActor.assumeIsolated {
                onActivate(identifier)
            }
        }
    }

    /// Removes the observer. Idempotent. Called from `applicationWillTerminate`.
    func invalidate() {
        if let token {
            center.removeObserver(token)
        }
        token = nil
    }

    /// Bundle identifier of the activated app in `notification`, `nil` if missing.
    nonisolated static func bundleIdentifier(from notification: Notification) -> String? {
        (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
    }
}
