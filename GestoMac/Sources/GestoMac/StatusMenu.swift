import GestoCore
import SwiftUI

/// Menu-bar icon: `hand.draw` while gestures run, `hand.raised.slash` otherwise.
/// The VoiceOver label carries the status because the icon is the only status indicator
/// while the menu is closed.
struct StatusMenuIcon: View {
    let model: GestureStatusModel

    var body: some View {
        Image(systemName: model.status == .running ? "hand.draw" : "hand.raised.slash")
            .accessibilityLabel("Gesto, " + StatusMenuContent.statusText(for: model.status))
    }
}

/// Menu content: version, status, permission hint, settings and quit.
struct StatusMenuContent: View {
    let model: GestureStatusModel
    #if DEBUG
    let recording: StrokeRecordingController
    #endif
    /// Opens the Accessibility pane in System Settings.
    let openAccessibilitySettings: () -> Void
    /// Opens Gesto's own settings window.
    let showSettingsWindow: () -> Void

    var body: some View {
        Text("Gesto \(GestoCore.version)")
        Text(Self.statusText(for: model.status))
        if model.status == .permissionMissing {
            Divider()
            Text("Gesto braucht Zugriff auf die Bedienungshilfen:")
            Text("Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen")
            Button("Bedienungshilfen öffnen …", action: openAccessibilitySettings)
        }
        #if DEBUG
        Divider()
        StrokeRecordingMenuSection(controller: recording, canStart: model.status == .running)
        #endif
        Divider()
        Button("Einstellungen …", action: showSettingsWindow)
            .keyboardShortcut(",")
        Button("Beenden") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// German status line for the menu.
    static func statusText(for status: GestureInputStatus) -> String {
        switch status {
        case .inactive: "Gesten inaktiv"
        case .paused: "Gesten pausiert"
        case .permissionMissing: "Berechtigung fehlt"
        case .running: "Gesten aktiv"
        case .unavailable: "Gesten nicht verfügbar"
        }
    }
}

#if DEBUG
/// Debug-only menu section for recording test fixtures (issue #8).
struct StrokeRecordingMenuSection: View {
    @Bindable var controller: StrokeRecordingController
    /// Starting needs a running event tap; stopping is always possible.
    let canStart: Bool

    var body: some View {
        Toggle("Mausbahnen aufzeichnen", isOn: $controller.isRecordingRequested)
            .disabled(!canStart && !controller.isRecording)
        if controller.isRecording {
            Text(Self.countText(controller.recordedStrokeCount, isFull: controller.isFull))
        }
    }

    /// "1 Mausbahn aufgezeichnet", "3 Mausbahnen aufgezeichnet", plus " (Maximum erreicht)".
    static func countText(_ count: Int, isFull: Bool) -> String {
        let base = count == 1 ? "1 Mausbahn aufgezeichnet" : "\(count) Mausbahnen aufgezeichnet"
        return isFull ? base + " (Maximum erreicht)" : base
    }
}
#endif
