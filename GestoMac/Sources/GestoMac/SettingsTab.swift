import Observation

/// Sections of the settings window, in display order. Titles are German UI strings.
enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general
    case gestures
    case permissions

    var id: Self { self }

    /// Tab title shown in the window and read by VoiceOver.
    var title: String {
        switch self {
        case .general: "Allgemein"
        case .gestures: "Gesten"
        case .permissions: "Berechtigungen"
        }
    }

    /// SF Symbol name for the tab.
    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .gestures: "hand.draw"
        case .permissions: "lock.shield"
        }
    }
}

/// Selected settings tab. Owned by `SettingsWindowController`, so the last tab is kept while
/// the app runs even though the window is released on close. Not persisted; issue #49 decides
/// about persistence.
@MainActor
@Observable
final class SettingsTabSelection {
    var tab: SettingsTab = .general
}
