import SwiftUI

/// "Allgemein" tab: pause gestures and launch at login (issue #50).
struct GeneralSettingsPane: View {
    @Bindable var settings: SettingsModel
    @Bindable var launchAtLogin: LaunchAtLoginModel

    static let gesturesHint = "Ausgeschaltet erkennt Gesto keine Gesten, und der Rechtsklick verhält sich wie ohne Gesto."
    static let approvalHint = "Der Anmeldestart muss in den Systemeinstellungen unter Allgemein → Anmeldeobjekte erlaubt werden."

    var body: some View {
        Form {
            Section {
                Toggle("Gesten erkennen", isOn: $settings.gesturesEnabled)
                Text(Self.gesturesHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Bei Anmeldung starten", isOn: $launchAtLogin.isEnabled)
                if launchAtLogin.needsApproval {
                    Text(Self.approvalHint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("Anmeldeobjekte öffnen …") { launchAtLogin.openSystemSettings() }
                }
                if let message = launchAtLogin.errorMessage {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }
}
