import GestoCore
import SwiftUI

/// "Darstellung" pane (issue #95): HUD position and trail line (#177), help bar on app activation (#29), its
/// duration (#28) and position (#177), the minimum stroke segment (#177), Liquid Glass (#38).
struct AppearanceSettingsPane: View {
    @Bindable var settings: SettingsModel
    /// `false` before macOS 26: the Liquid Glass switch stays visible but disabled (issue #38).
    var isLiquidGlassSupported: Bool = OverlayMaterial.isLiquidGlassSupported

    static var helpBarOnActivationTitle: String {
        Localization.text(
            de: "Hilfeleiste beim App-Wechsel zeigen",
            en: "Show help bar when switching apps"
        )
    }
    static var helpBarHint: String {
        Localization.text(
            de: "So lange bleibt die Hilfeleiste stehen. Ein Klick schließt sie früher.",
            en: "How long the help bar stays. A click closes it sooner."
        )
    }
    static var liquidGlassTitle: String { Localization.text(de: "Liquid Glass verwenden", en: "Use Liquid Glass") }
    static var liquidGlassHint: String {
        Localization.text(
            de: "Gilt für die Hilfeleiste und das App-Menü.",
            en: "Applies to the help bar and the app menu."
        )
    }
    static var liquidGlassUnsupportedHint: String {
        Localization.text(
            de: "Erfordert macOS 26 oder neuer",
            en: "Requires macOS 26 or later"
        )
    }

    static var helpBarSectionTitle: String { Localization.text(de: "Hilfeleiste", en: "Help Bar") }
    static let helpBarSectionSymbol = "rectangle.bottomthird.inset.filled"
    static let materialSectionTitle = "Material"
    static let materialSectionSymbol = "drop"
    static var helpBarOnActivationSubtitle: String {
        Localization.text(
            de: "Zeigt nach jedem App-Wechsel die Gesten der aktiven App.",
            en: "Shows the gestures of the active app after every app switch."
        )
    }
    static var durationTitle: String { Localization.text(de: "Anzeigedauer", en: "Display Duration") }

    /// Hint below the Liquid Glass switch.
    static func liquidGlassHint(isSupported: Bool) -> String {
        isSupported ? liquidGlassHint : liquidGlassUnsupportedHint
    }

    /// "Hilfeleiste: 1 Sekunde", "Hilfeleiste: 4 Sekunden".
    static func durationText(seconds: Int) -> String {
        seconds == 1 ? Localization.text(de: "Hilfeleiste: 1 Sekunde", en: "Help bar: 1 second") : Localization.text(de: "Hilfeleiste: \(seconds) Sekunden", en: "Help bar: \(seconds) seconds")
    }

    /// ↺ for Liquid Glass only where the switch is usable.
    static func showsLiquidGlassReset(isSupported: Bool, isModified: Bool) -> Bool {
        isSupported && isModified
    }

    /// Resets the help bar group to its default (issue #95).
    private var resetHelpBar: @MainActor () -> Void {
        { settings.reset(.helpBar) }
    }

    /// Resets Liquid Glass to its default (issue #95).
    private var resetLiquidGlass: @MainActor () -> Void {
        { settings.reset(.liquidGlass) }
    }

    var body: some View {
        Form {
            HUDSettingsSection(settings: settings)
            TrailSettingsSection(settings: settings)

            Section {
                SettingsRow(
                    Self.helpBarOnActivationTitle,
                    subtitle: Self.helpBarOnActivationSubtitle,
                    reset: settings.isModified(.helpBar) ? resetHelpBar : nil
                ) {
                    Toggle(Self.helpBarOnActivationTitle, isOn: $settings.showsHelpBarOnActivation)
                        .toggleStyle(.switch)
                }
                if settings.showsHelpBarOnActivation {
                    SettingsSubPanel {
                        SettingsRow(Self.durationTitle, subtitle: Self.helpBarHint) {
                            HStack(spacing: 6) {
                                Text(Self.durationText(seconds: settings.helpBarDurationSeconds))
                                    .monospacedDigit()
                                    .accessibilityHidden(true)
                                Stepper(
                                    Self.durationText(seconds: settings.helpBarDurationSeconds),
                                    value: $settings.helpBarDurationSeconds,
                                    in: GestoSettings.helpBarDurationRange
                                )
                                .labelsHidden()
                            }
                        }
                    }
                }
                // Where the bar appears (issue #177): a preview to drag and the same presets as the HUD.
                OverlayPositionPreview(
                    position: settings.helpBarPosition,
                    kind: .helpBar,
                    placeholderTitle: Self.helpBarSectionTitle,
                    onCommit: { settings.helpBarPosition = .screen($0) }
                )
                .frame(maxWidth: .infinity)
                SettingsRow(
                    OverlaySettingsText.positionTitle,
                    subtitle: OverlayPositionPreview.hint,
                    reset: settings.resetAction(for: .helpBarPosition)
                ) {
                    OverlayPositionPicker(position: $settings.helpBarPosition)
                }
            } header: {
                SettingsSectionHeader(title: Self.helpBarSectionTitle, systemImage: Self.helpBarSectionSymbol)
            }

            ToleranceSettingsSection(settings: settings)

            Section {
                SettingsRow(
                    Self.liquidGlassTitle,
                    subtitle: Self.liquidGlassHint(isSupported: isLiquidGlassSupported),
                    reset: Self.showsLiquidGlassReset(
                        isSupported: isLiquidGlassSupported,
                        isModified: settings.isModified(.liquidGlass)
                    ) ? resetLiquidGlass : nil
                ) {
                    Toggle(
                        Self.liquidGlassTitle,
                        isOn: isLiquidGlassSupported ? $settings.liquidGlassEnabled : .constant(false)
                    )
                    .toggleStyle(.switch)
                    .disabled(!isLiquidGlassSupported)
                }
            } header: {
                SettingsSectionHeader(title: Self.materialSectionTitle, systemImage: Self.materialSectionSymbol)
            }
        }
        .formStyle(.grouped)
    }
}
