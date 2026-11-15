import AppKit
import GestoCore
import os

/// Platform seam: starts or activates an app of the app menu (issue #24). Faked in tests.
@MainActor
protocol AppLauncher: AnyObject {
    func launch(_ app: LauncherApp)
}

/// macOS implementation. Resolves the bundle identifier through LaunchServices at launch time, so
/// an app that was moved or updated still starts. `openApplication` behaves like a Dock click: it
/// starts the app, or activates and reopens a running one.
@MainActor
final class WorkspaceAppLauncher: AppLauncher {
    nonisolated private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "menu")

    private let resolveURL: @MainActor (String) -> URL?
    /// Opens the app at the URL; calls `onFailure` if the system could not open it.
    private let openApplication: @MainActor (URL, _ onFailure: @escaping @MainActor () -> Void) -> Void
    private let onUnavailable: @MainActor (LauncherApp) -> Void

    /// The defaults use LaunchServices and `NSWorkspace`; tests pass recording closures.
    init(
        resolveURL: @escaping @MainActor (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) },
        openApplication: @escaping @MainActor (URL, _ onFailure: @escaping @MainActor () -> Void) -> Void = {
            WorkspaceAppLauncher.openApplication($0, onFailure: $1)
        },
        onUnavailable: @escaping @MainActor (LauncherApp) -> Void = { _ in NSSound.beep() }
    ) {
        self.resolveURL = resolveURL
        self.openApplication = openApplication
        self.onUnavailable = onUnavailable
    }

    /// Opens the app. If it is not installed (any more), or the system cannot open it (damaged or
    /// blocked app): a warning in the log and `onUnavailable(app)`.
    func launch(_ app: LauncherApp) {
        guard let url = resolveURL(app.bundleIdentifier) else {
            Self.logger.warning("App \(app.bundleIdentifier, privacy: .private) is not installed")
            onUnavailable(app)
            return
        }
        openApplication(url) { [onUnavailable] in onUnavailable(app) }
    }

    /// Starts or activates the app at `url`. An error is logged and reported through `onFailure`,
    /// on the main actor.
    static func openApplication(_ url: URL, onFailure: @escaping @MainActor () -> Void) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            if let error {
                logger.error("Could not open an app: \(error.localizedDescription, privacy: .private)")
                Task { @MainActor in onFailure() }
            }
        }
    }
}
