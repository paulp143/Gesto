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
    func pickApplication(completion: @escaping @MainActor (ApplicationPickResult) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = "Auswählen"
        panel.message = "App für das App-Menü auswählen"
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
