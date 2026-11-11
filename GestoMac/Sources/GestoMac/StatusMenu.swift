import GestoCore
import SwiftUI

/// Menu-bar icon: `hand.draw` while gestures run, `hand.raised.slash` otherwise.
struct StatusMenuIcon: View {
    let model: GestureStatusModel

    var body: some View {
        Image(systemName: model.status == .running ? "hand.draw" : "hand.raised.slash")
            .accessibilityLabel("Gesto")
    }
}

/// Menu content: version, status, permission hint and quit.
struct StatusMenuContent: View {
    let model: GestureStatusModel
    let openSettings: () -> Void

    var body: some View {
        Text("Gesto \(GestoCore.version)")
        Text(Self.statusText(for: model.status))
        if model.status == .permissionMissing {
            Divider()
            Text("Gesto braucht Zugriff auf die Bedienungshilfen:")
            Text("Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen")
            Button("Bedienungshilfen öffnen …", action: openSettings)
        }
        Divider()
        Button("Beenden") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// German status line for the menu.
    static func statusText(for status: GestureInputStatus) -> String {
        switch status {
        case .inactive: "Gesten inaktiv"
        case .permissionMissing: "Berechtigung fehlt"
        case .running: "Gesten aktiv"
        case .unavailable: "Gesten nicht verfügbar"
        }
    }
}
