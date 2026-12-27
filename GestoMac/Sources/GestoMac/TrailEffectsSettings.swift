import GestoCore
import SwiftUI

/// Texts of the advanced trail settings (issue #306). macOS only, so they are not part of
/// `OverlaySettingsText`, which must match the Linux settings word for word.
enum TrailEffectsText {
    static var advancedTitle: String { Localization.text(de: "Erweitert", en: "Advanced") }
    static var glowTitle: String { Localization.text(de: "Leuchten", en: "Glow") }
    static var glowSubtitle: String {
        Localization.text(de: "Weicher Schein unter der Linie.", en: "Soft glow beneath the line.")
    }
    static var arrowTitle: String { Localization.text(de: "Pfeil an der Spitze", en: "Arrow at the tip") }
    static var arrowSubtitle: String {
        Localization.text(de: "Zeigt die Richtung der Bewegung.", en: "Shows the direction of movement.")
    }
    static var arrowSizeTitle: String { Localization.text(de: "Pfeilgröße", en: "Arrow size") }

    /// "120 %" (German, with a space) or "120%" (English).
    static func percentText(_ percent: Int) -> String {
        Localization.text(de: "\(percent) %", en: "\(percent)%")
    }
}

/// "Erweitert" below the line settings (issue #306): glow, arrow and, while the arrow is on, its size.
/// The size slider keeps its value locally and writes when a drag ends or once the value rests, like
/// the tolerance slider, so the settings file is not rewritten for every step.
struct TrailEffectsDisclosure: View {
    @Bindable var settings: SettingsModel
    @State private var isExpanded = false
    @State private var sizeWriter = SettlingWriter<Int>()

    private var shownPercent: Int { sizeWriter.pending ?? settings.trailArrowScalePercent }

    private var sizeSlider: Binding<Double> {
        Binding(
            get: { Double(shownPercent) },
            set: { value in
                sizeWriter.propose(Int(value.rounded())) { settings.trailArrowScalePercent = $0 }
            }
        )
    }

    private func finishEditing(_ isEditing: Bool) {
        if !isEditing { sizeWriter.flush() }
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            SettingsRow(TrailEffectsText.glowTitle, subtitle: TrailEffectsText.glowSubtitle) {
                Toggle(TrailEffectsText.glowTitle, isOn: $settings.trailShowsGlow)
                    .toggleStyle(.switch)
            }
            SettingsRow(TrailEffectsText.arrowTitle, subtitle: TrailEffectsText.arrowSubtitle) {
                Toggle(TrailEffectsText.arrowTitle, isOn: $settings.trailShowsArrow)
                    .toggleStyle(.switch)
            }
            if settings.trailShowsArrow {
                SettingsSubPanel {
                    SettingsRow(TrailEffectsText.arrowSizeTitle) {
                        HStack(spacing: 8) {
                            Slider(
                                value: sizeSlider,
                                in: Double(TrailEffects.arrowScaleRange.lowerBound)...Double(TrailEffects.arrowScaleRange.upperBound),
                                step: Double(TrailEffects.arrowScaleStep),
                                onEditingChanged: finishEditing
                            )
                            .frame(width: 160)
                            .accessibilityLabel(TrailEffectsText.arrowSizeTitle)
                            .accessibilityValue(TrailEffectsText.percentText(shownPercent))
                            Text(TrailEffectsText.percentText(shownPercent))
                                .monospacedDigit()
                                // The slider already announces the value.
                                .accessibilityHidden(true)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                }
            }
        } label: {
            // The whole header row opens the section; the reset button keeps its own tap.
            SettingsRow(TrailEffectsText.advancedTitle, reset: settings.resetAction(for: .trailEffects)) {
                EmptyView()
            }
            .contentShape(Rectangle())
            .onTapGesture {
                // The triangle animates on its own; a tap on the header needs the same animation.
                withAnimation { isExpanded.toggle() }
            }
        }
        .onDisappear { sizeWriter.flush() }
    }
}
