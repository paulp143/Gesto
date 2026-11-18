import Observation

/// Sections of the settings window, in display order. Titles are German UI strings.
enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general
    case gestures
    case apps
    case blocked
    case appMenu
    case permissions

    var id: Self { self }

    /// Tab title shown in the window and read by VoiceOver.
    var title: String {
        switch self {
        case .general: "Allgemein"
        case .gestures: "Gesten"
        case .apps: "Apps"
        case .blocked: "Gesperrt"
        case .appMenu: "App-Menü"
        case .permissions: "Berechtigungen"
        }
    }

    /// SF Symbol name for the tab.
    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .gestures: "hand.draw"
        case .apps: "square.grid.2x2"
        case .blocked: "nosign"
        case .appMenu: "circle.grid.cross"
        case .permissions: "lock.shield"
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
}
