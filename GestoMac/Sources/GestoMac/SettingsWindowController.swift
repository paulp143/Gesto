/// One settings window as the controller sees it. The AppKit implementation is
/// `AppKitSettingsWindow`; tests use a fake.
@MainActor
protocol SettingsWindowHandle: AnyObject {
    /// Called once when the window is about to close. The controller then drops the handle.
    var onClose: (@MainActor () -> Void)? { get set }
    /// Activates the app and brings the window to the front, making it key.
    func show()
}

/// Creates settings windows. Called only when no window is open.
@MainActor
protocol SettingsWindowFactory {
    func makeWindow(selection: SettingsTabSelection) -> any SettingsWindowHandle
}

/// Owns at most one settings window. Creates it on demand, reuses it while it is open and
/// drops it on close, so a closed window costs no memory or CPU.
@MainActor
final class SettingsWindowController {
    /// Selected tab. Outlives the window, so reopening shows the last tab.
    let selection = SettingsTabSelection()
    /// Fires with `true` just before a newly created window is shown and with `false` after it
    /// closed, never for a reused window. The platform layer uses it to behave like a normal app
    /// (Dock icon, app switcher) only while the window is open. `true` comes before `show()`,
    /// because a window of a menu-bar-only app does not get focus otherwise.
    var onWindowPresenceChange: (@MainActor (Bool) -> Void)?
    private let factory: any SettingsWindowFactory
    private var window: (any SettingsWindowHandle)?

    init(factory: any SettingsWindowFactory) {
        self.factory = factory
    }

    /// True while a window exists, i.e. between `show` and its close.
    var isWindowOpen: Bool { window != nil }

    /// Shows the open window or creates one. A non-nil `tab` selects that tab first (issue #51).
    func show(tab: SettingsTab? = nil) {
        if let tab {
            selection.tab = tab
        }
        if let window {
            window.show()
            return
        }
        let handle = factory.makeWindow(selection: selection)
        // The identity check ignores a late close of an older window, so it cannot drop a newer one.
        handle.onClose = { [weak self, weak handle] in
            guard let self, let handle, self.window === handle else { return }
            self.window = nil
            self.onWindowPresenceChange?(false)
        }
        window = handle
        onWindowPresenceChange?(true)
        handle.show()
    }
}
