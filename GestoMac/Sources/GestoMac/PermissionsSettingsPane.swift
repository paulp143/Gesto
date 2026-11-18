import SwiftUI

/// "Berechtigungen" tab: Accessibility status and the way to grant it (issue #51).
/// Updates through `GestureStatusModel`; no polling.
struct PermissionsSettingsPane: View {
    let status: GestureStatusModel
    let openAccessibilitySettings: @MainActor () -> Void

    static let explanation = "Gesto braucht Zugriff auf die Bedienungshilfen, um Gesten in allen Apps zu erkennen und Tastenkürzel zu senden."
    static let settingsPath = "Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen"
    static let sectionTitle = "Bedienungshilfen"
    static let sectionSymbol = "lock.shield"

    static func statusText(isGranted: Bool) -> String {
        isGranted ? "Zugriff auf die Bedienungshilfen ist erteilt." : "Zugriff auf die Bedienungshilfen fehlt."
    }

    static func symbolName(isGranted: Bool) -> String {
        isGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Image(systemName: Self.symbolName(isGranted: status.isPermissionGranted))
                        .foregroundStyle(status.isPermissionGranted ? .green : .orange)
                        .accessibilityHidden(true)
                    Text(Self.statusText(isGranted: status.isPermissionGranted))
                }
                Text(Self.explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(Self.settingsPath)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Bedienungshilfen öffnen …") { openAccessibilitySettings() }
            } header: {
                SettingsSectionHeader(title: Self.sectionTitle, systemImage: Self.sectionSymbol)
            }
        }
        .formStyle(.grouped)
    }
}
