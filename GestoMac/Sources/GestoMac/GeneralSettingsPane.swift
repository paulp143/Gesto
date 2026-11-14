import GestoCore
import SwiftUI

/// "Allgemein" tab: pause gestures, help bar duration (issue #28), help bar on app activation (issue #29)
/// and launch at login (issue #50).
struct GeneralSettingsPane: View {
    @Bindable var settings: SettingsModel
    @Bindable var launchAtLogin: LaunchAtLoginModel

    static let gesturesHint = "Ausgeschaltet erkennt Gesto keine Gesten, und der Rechtsklick verhält sich wie ohne Gesto."
    static let helpBarOnActivationTitle = "Hilfeleiste beim App-Wechsel zeigen"
    static let helpBarHint = "So lange bleibt die Hilfeleiste am unteren Bildschirmrand stehen. Ein Klick schließt sie früher."
    static let approvalHint = "Der Anmeldestart muss in den Systemeinstellungen unter Allgemein → Anmeldeobjekte erlaubt werden."

    /// "Hilfeleiste: 1 Sekunde", "Hilfeleiste: 4 Sekunden".
    static func durationText(seconds: Int) -> String {
        seconds == 1 ? "Hilfeleiste: 1 Sekunde" : "Hilfeleiste: \(seconds) Sekunden"
    }

    var body: some View {
        Form {
            Section {
                Toggle("Gesten erkennen", isOn: $settings.gesturesEnabled)
                Text(Self.gesturesHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle(Self.helpBarOnActivationTitle, isOn: $settings.showsHelpBarOnActivation)
                Stepper(value: $settings.helpBarDurationSeconds, in: GestoSettings.helpBarDurationRange) {
                    Text(Self.durationText(seconds: settings.helpBarDurationSeconds))
                }
                .disabled(!settings.showsHelpBarOnActivation)
                Text(Self.helpBarHint)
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
