import GestoCore
import Observation

/// Main-actor UI mirror of `SettingsStore`, bindable from the menu and the settings window.
/// The only subscriber of `store.onChange`; forwards changes through `onChange`.
@MainActor
@Observable
final class SettingsModel {
    private(set) var settings: GestoSettings
    /// Fires after the mirror updated. Used by `AppDelegate` to apply settings to the input controller.
    @ObservationIgnored var onChange: (@MainActor (GestoSettings) -> Void)?
    @ObservationIgnored private let store: SettingsStore

    init(store: SettingsStore) {
        self.store = store
        self.settings = store.settings
        store.onChange = { [weak self] settings in
            self?.storeDidChange(settings)
        }
    }

    /// Binding target for "Gesten erkennen". Writing persists and applies immediately.
    var gesturesEnabled: Bool {
        get { settings.gesturesEnabled }
        set { store.update { $0.gesturesEnabled = newValue } }
    }

    /// Whether `action` may fire (issue #53). Reads the mirror, so SwiftUI tracks it.
    func isActionEnabled(_ action: GestureAction) -> Bool {
        settings.isActionEnabled(action)
    }

    /// Switches `action` on or off. Writing persists and reaches the hot path through `onChange`.
    func setAction(_ action: GestureAction, enabled: Bool) {
        store.update { $0.setAction(action, enabled: enabled) }
    }

    /// Binding target per action: `$settings[isActionEnabled: .undo]` with `@Bindable`.
    subscript(isActionEnabled action: GestureAction) -> Bool {
        get { isActionEnabled(action) }
        set { setAction(action, enabled: newValue) }
    }

    /// The apps of the app menu, one per direction. Reads the mirror, so SwiftUI tracks it.
    var launcherApps: MenuSlots<LauncherApp> { settings.launcherApps }

    /// Puts `app` into the slot of `direction`, or clears the slot for `nil`. Writing persists and
    /// reaches the event tap through `onChange`.
    func setLauncherApp(_ app: LauncherApp?, for direction: MenuDirection) {
        store.update { $0.setLauncherApp(app, for: direction) }
    }

    private func storeDidChange(_ settings: GestoSettings) {
        self.settings = settings
        onChange?(settings)
    }
}
