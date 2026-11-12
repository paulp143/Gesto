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
        }
        window = handle
        handle.show()
    }
}
