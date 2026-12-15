import AppKit
import GestoCore
import UniformTypeIdentifiers

/// Outcome of asking the user for an app.
enum ApplicationPickResult: Equatable {
    case cancelled
    case picked(LauncherApp)
    /// The chosen item is not an app with a bundle identifier.
    case invalid
}

/// Platform seam for choosing an app in the settings (issue #24). Faked in tests.
@MainActor
protocol ApplicationPicker: AnyObject {
    /// Asks for an app without blocking. `completion` runs once on the main actor.
    func pickApplication(completion: @escaping @MainActor (ApplicationPickResult) -> Void)
}

/// Reads the bundle identifier and display name of an app bundle.
enum LauncherAppReader {
    /// The installed app for `bundleIdentifier` via NSWorkspace, or `nil` if none is installed.
    /// Used for the names of bundled profiles, once at startup (issue #73).
    static func installedApp(bundleIdentifier: String) -> LauncherApp? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }
        return launcherApp(atBundleURL: url)
    }

    /// `nil` if `url` is not a bundle or has no valid bundle identifier. The name is the file
    /// name without `.app`, like the Finder shows it.
    static func launcherApp(atBundleURL url: URL) -> LauncherApp? {
        guard let identifier = Bundle(url: url)?.bundleIdentifier else { return nil }
        var name = FileManager.default.displayName(atPath: url.path)
        if name.hasSuffix(".app") { name.removeLast(4) }
        return LauncherApp(bundleIdentifier: identifier, name: name)
    }
}

/// macOS implementation: the standard open panel, limited to applications.
@MainActor
final class OpenPanelApplicationPicker: ApplicationPicker {
    /// Shown at the top of the open panel, e.g. for the app menu or an app profile (issue #73).
    let message: String

    init(message: String = Localization.text(de: "App für das App-Menü auswählen", en: "Choose an app for the app menu")) {
        self.message = message
    }

    func pickApplication(completion: @escaping @MainActor (ApplicationPickResult) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = Localization.text(de: "Auswählen", en: "Choose")
        panel.message = message
        panel.begin { response in
            guard response == .OK, let url = panel.url else {
                completion(.cancelled)
                return
            }
            if let app = LauncherAppReader.launcherApp(atBundleURL: url) {
                completion(.picked(app))
            } else {
                completion(.invalid)
            }
        }
    }
}
