import GestoCore
import Observation

/// Sections of the settings window, in sidebar order. Titles are German or English, see `Localization`.
enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general
    case appearance
    case gestures
    case apps
    case appMenu
    case searchMenu
    case blocked
    case permissions
    case about

    var id: Self { self }

    /// Tab title shown in the sidebar and read by VoiceOver.
    var title: String {
        switch self {
        case .general: Localization.text(de: "Allgemein", en: "General")
        case .appearance: Localization.text(de: "Darstellung", en: "Appearance")
        case .gestures: Localization.text(de: "Gesten", en: "Gestures")
        case .apps: Localization.text(de: "Apps", en: "Apps")
        case .appMenu: Localization.text(de: "App-Menü", en: "App Menu")
        case .searchMenu: Localization.text(de: "Such-Menü", en: "Search Menu")
        case .blocked: Localization.text(de: "Gesperrt", en: "Blocked")
        case .permissions: Localization.text(de: "Berechtigungen", en: "Permissions")
        case .about: Localization.text(de: "Über Gesto", en: "About Gesto")
        }
    }

    /// SF Symbol name for the tab.
    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .gestures: "hand.draw"
        case .apps: "square.grid.2x2"
        case .appMenu: "circle.grid.cross"
        case .searchMenu: "magnifyingglass"
        case .blocked: "nosign"
        case .permissions: "lock.shield"
        case .about: "info.circle"
        }
    }
}

/// Selected settings tab. Owned by `SettingsWindowController`, so the last tab is kept while
/// the app runs even though the window is released on close. Not persisted (decided in #49):
/// the window opens on the session's last tab or the tab a caller requests.
@MainActor
@Observable
final class SettingsTabSelection {
    var tab: SettingsTab = .general

    /// Adapter for `List(selection:)`, which needs an optional. `nil` (deselect) keeps the current tab (issue #95).
    var sidebarTab: SettingsTab? {
        get { tab }
        set { if let newValue { tab = newValue } }
    }
}
