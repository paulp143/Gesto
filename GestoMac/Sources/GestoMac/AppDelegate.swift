import AppKit
import GestoCore
import os

/// Owns the system-wide gesture input for the app's lifetime.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "gesture")

    private var gestureSource: (any GestureInputSource)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let source = MacGestureEventTap { gesture in
            // Executing the action is issue #7. Only symbols and action names are logged,
            // never coordinates.
            let action = ActionMap.globalDefaults.action(for: gesture)
            Self.logger.info("Gesture \(gesture.description, privacy: .private) -> \(action?.rawValue ?? "none", privacy: .private)")
        }
        // Kept even if start fails, so the permission flow (issue #6) can retry.
        gestureSource = source
        do {
            try source.start()
        } catch {
            Self.logger.error("Gesture input unavailable (\(String(describing: error), privacy: .public)). Grant Accessibility permission and relaunch.")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        gestureSource?.stop()
    }
}
