import GestoCore
import SwiftUI

/// "Allgemein" tab: pause gestures, help bar duration (issue #28), help bar on app activation (issue #29)
/// launch at login (issue #50), Liquid Glass (issue #38) and restarting the tutorial (issue #103).
struct GeneralSettingsPane: View {
    @Bindable var settings: SettingsModel
    @Bindable var launchAtLogin: LaunchAtLoginModel
    /// Opens the onboarding tutorial at step 1 (issue #103). Changes no setting.
    let startTutorial: @MainActor () -> Void
    /// `false` before macOS 26: the Liquid Glass switch stays visible but disabled (issue #38).
    var isLiquidGlassSupported: Bool = OverlayMaterial.isLiquidGlassSupported

    static let gesturesHint = "Ausgeschaltet erkennt Gesto keine Gesten, und der Rechtsklick verhält sich wie ohne Gesto."
    static let helpBarOnActivationTitle = "Hilfeleiste beim App-Wechsel zeigen"
    static let helpBarHint = "So lange bleibt die Hilfeleiste am unteren Bildschirmrand stehen. Ein Klick schließt sie früher."
    static let liquidGlassTitle = "Liquid Glass verwenden"
    static let liquidGlassHint = "Gilt für die Hilfeleiste und das App-Menü."
    static let liquidGlassUnsupportedHint = "Erfordert macOS 26 oder neuer"
    static let approvalHint = "Der Anmeldestart muss in den Systemeinstellungen unter Allgemein → Anmeldeobjekte erlaubt werden."
    static let tutorialSectionTitle = "Einführung"
    static let restartTutorialTitle = "Tutorial erneut starten"
    static let restartTutorialHint = "Zeigt die Einführung mit Grundgesten, App-Menü und Einstellungen noch einmal. Das Starten ändert nichts. Änderungen im Schritt App-Menü gelten wirklich."

    /// Hint below the Liquid Glass switch.
    static func liquidGlassHint(isSupported: Bool) -> String {
        isSupported ? liquidGlassHint : liquidGlassUnsupportedHint
    }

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
                Toggle(
                    Self.liquidGlassTitle,
                    isOn: isLiquidGlassSupported ? $settings.liquidGlassEnabled : .constant(false)
                )
                .disabled(!isLiquidGlassSupported)
                Text(Self.liquidGlassHint(isSupported: isLiquidGlassSupported))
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
            Section(Self.tutorialSectionTitle) {
                Button(Self.restartTutorialTitle) { startTutorial() }
                Text(Self.restartTutorialHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
