import GestoCore
import SwiftUI

/// "Berechtigungen" tab: Accessibility status and the way to grant it (issue #51).
/// Updates through `GestureStatusModel`; no polling.
struct PermissionsSettingsPane: View {
    let status: GestureStatusModel
    let openAccessibilitySettings: @MainActor () -> Void

    static var explanation: String {
        Localization.text(
            de: "Gesto braucht Zugriff auf die Bedienungshilfen, um Gesten in allen Apps zu erkennen und Tastenkürzel zu senden.",
            en: "Gesto needs access to Accessibility to recognize gestures in all apps and to send keyboard shortcuts."
        )
    }
    static var settingsPath: String {
        Localization.text(
            de: "Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen",
            en: "System Settings → Privacy & Security → Accessibility"
        )
    }
    static var sectionTitle: String { Localization.text(de: "Bedienungshilfen", en: "Accessibility") }
    static let sectionSymbol = "lock.shield"

    static func statusText(isGranted: Bool) -> String {
        isGranted ? Localization.text(de: "Zugriff auf die Bedienungshilfen ist erteilt.", en: "Access to Accessibility is granted.") : Localization.text(de: "Zugriff auf die Bedienungshilfen fehlt.", en: "Access to Accessibility is missing.")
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
                Button(GestureStatusPresentation.openAccessibilityTitle) { openAccessibilitySettings() }
            } header: {
                SettingsSectionHeader(title: Self.sectionTitle, systemImage: Self.sectionSymbol)
            }
        }
        .formStyle(.grouped)
    }
}
