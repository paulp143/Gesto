import AppKit

/// Frontmost app and the last activated app other than Gesto, from app activation events (no
/// polling, issue #113). The last one is the target of "Aktuelle Seite deaktivieren" while Gesto's
/// own window is in front; the frontmost one decides the gesture block state (issue #112).
@MainActor
final class ForegroundAppTracker {
    private(set) var frontmostBundleIdentifier: String?
    private(set) var lastForeignBundleIdentifier: String?
    private let ownBundleIdentifier: String?
    private let processIdentifier: @MainActor (String) -> pid_t?

    /// - Parameter processIdentifier: Resolves a running app's PID. Called only from `lastForeignApplication()`.
    init(
        ownBundleIdentifier: String?,
        initialBundleIdentifier: String?,
        processIdentifier: @escaping @MainActor (String) -> pid_t? = { identifier in
            NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                .first { !$0.isTerminated }?.processIdentifier
        }
    ) {
        self.ownBundleIdentifier = ownBundleIdentifier
        self.processIdentifier = processIdentifier
        recordActivation(bundleIdentifier: initialBundleIdentifier)
    }

    /// One activation. `nil` or a foreign app replaces the last foreign app; Gesto itself
    /// (case-insensitive) keeps it.
    func recordActivation(bundleIdentifier: String?) {
        frontmostBundleIdentifier = bundleIdentifier
        if let bundleIdentifier, let ownBundleIdentifier,
           bundleIdentifier.lowercased() == ownBundleIdentifier.lowercased() {
            return
        }
        lastForeignBundleIdentifier = bundleIdentifier
    }

    /// For `BrowserSiteReader.frontmostApplication`: the last foreign app with its current PID, or
    /// `nil` if there is none or it no longer runs. Resolves the PID now (button click only).
    func lastForeignApplication() -> (bundleIdentifier: String, pid: pid_t)? {
        guard let identifier = lastForeignBundleIdentifier, let pid = processIdentifier(identifier) else {
            return nil
        }
        return (identifier, pid)
    }
}
