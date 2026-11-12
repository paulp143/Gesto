import GestoCore

/// German status text and SF Symbol per `GestureInputStatus`, shared by menu icon and menu.
enum GestureStatusPresentation {
    static func text(for status: GestureInputStatus) -> String {
        switch status {
        case .inactive: "Gesten inaktiv"
        case .paused: "Gesten pausiert"
        case .permissionMissing: "Berechtigung fehlt"
        case .running: "Gesten aktiv"
        case .unavailable: "Gesten nicht verfügbar"
        }
    }

    static func symbolName(for status: GestureInputStatus) -> String {
        switch status {
        case .running: "hand.draw"
        case .paused: "pause.circle"
        case .inactive, .permissionMissing, .unavailable: "hand.raised.slash"
        }
    }
}
