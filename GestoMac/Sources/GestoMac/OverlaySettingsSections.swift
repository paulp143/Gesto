import GestoCore
import SwiftUI

/// Strings of the overlay sections in "Darstellung" (issue #177). Must equal the Linux
/// `AppearancePaneModel` literally; tests on both sides check the same texts.
enum OverlaySettingsText {
    static let hudSectionTitle = "HUD"
    static let hudSectionSymbol = "rectangle.on.rectangle"
    static let trailSectionTitle = "Linie"
    static let trailSectionSymbol = "scribble"
    static let recognitionSectionTitle = "Erkennung"
    static let recognitionSectionSymbol = "ruler"
    static let positionTitle = "Position"
    static let customPositionTitle = "Eigene Position"
    static let accentToggleTitle = "Akzentfarbe verwenden"
    static let colorTitle = "Farbe"
    static let toleranceTitle = "Toleranz"
    static let toleranceSubtitle =
        "Strecke, die die Maus zurücklegen muss, bevor eine neue Richtung zählt. Kürzere Bewegungen gelten als Klick."
    /// Colour a custom line starts with when the user turns "Akzentfarbe verwenden" off.
    static let customColorStart: UInt32 = 0x3584E4

    static func presetTitle(_ preset: OverlayPreset) -> String {
        switch preset {
        case .bottomCenter: "Unten Mitte"
        case .center: "Mitte"
        case .topCenter: "Oben Mitte"
        case .topLeft: "Oben links"
        case .topRight: "Oben rechts"
        case .bottomLeft: "Unten links"
        case .bottomRight: "Unten rechts"
        case .pointer: "Am Zeiger"
        }
    }

    static func stepTitle(_ step: DirectionTolerance.Step) -> String {
        switch step {
        case .low: "niedrig"
        case .medium: "mittel"
        case .high: "hoch"
        }
    }

    /// "Linienbreite: 4 px".
    static func trailWidthText(_ width: Int) -> String {
        "Linienbreite: \(width) px"
    }

    /// "20 px (mittel)" for a named step, "25 px" otherwise.
    static func toleranceText(points: Int) -> String {
        guard let step = DirectionTolerance.step(forPoints: points) else { return "\(points) px" }
        return "\(points) px (\(stepTitle(step)))"
    }
}

extension SettingsModel {
    /// The ↺ action of `setting`, or `nil` while it is at its default, so the button is left out of the view
    /// tree (issue #95).
    func resetAction(for setting: ResettableSetting) -> (@MainActor () -> Void)? {
        guard isModified(setting) else { return nil }
        return { self.reset(setting) }
    }
}

/// Picker over the presets. While the position is custom (dragged in the preview) it also shows a disabled
/// "Eigene Position" entry, so the picker never claims a preset that is not set.
struct OverlayPositionPicker: View {
    @Binding var position: OverlayPosition

    private var selection: Binding<OverlayPreset?> {
        Binding(
            get: { OverlayPreset.matching(position) },
            set: { if let preset = $0 { position = preset.position } }
        )
    }

    var body: some View {
        Picker(OverlaySettingsText.positionTitle, selection: selection) {
            ForEach(OverlayPreset.allCases, id: \.self) { preset in
                Text(OverlaySettingsText.presetTitle(preset)).tag(Optional(preset))
            }
            if OverlayPreset.matching(position) == nil {
                Text(OverlaySettingsText.customPositionTitle)
                    .tag(OverlayPreset?.none)
                    .disabled(true)
            }
        }
    }
}

/// HUD position: a preview to drag and a preset picker (issue #177).
struct HUDSettingsSection: View {
    @Bindable var settings: SettingsModel

    var body: some View {
        Section {
            OverlayPositionPreview(
                position: settings.hudPosition,
                kind: .hud,
                placeholderTitle: OverlaySettingsText.hudSectionTitle,
                onCommit: { settings.hudPosition = .screen($0) }
            )
            .frame(maxWidth: .infinity)
            SettingsRow(
                OverlaySettingsText.positionTitle,
                subtitle: OverlayPositionPreview.hint,
                reset: settings.resetAction(for: .hudPosition)
            ) {
                OverlayPositionPicker(position: $settings.hudPosition)
            }
        } header: {
            SettingsSectionHeader(
                title: OverlaySettingsText.hudSectionTitle,
                systemImage: OverlaySettingsText.hudSectionSymbol
            )
        }
    }
}

/// Look of the line drawn during a gesture: width and colour (issue #177).
struct TrailSettingsSection: View {
    @Bindable var settings: SettingsModel

    private var usesAccent: Binding<Bool> {
        Binding(
            get: { settings.trailColor == .accent },
            set: { settings.trailColor = $0 ? .accent : .rgb(OverlaySettingsText.customColorStart) }
        )
    }

    private var color: Binding<Color> {
        Binding(
            get: { TrailColorConversion.color(settings.trailColor) },
            set: { settings.trailColor = TrailColorConversion.trailColor(from: $0) }
        )
    }

    var body: some View {
        Section {
            SettingsRow(
                OverlaySettingsText.trailWidthText(settings.trailWidth),
                reset: settings.resetAction(for: .trail)
            ) {
                Stepper(
                    OverlaySettingsText.trailWidthText(settings.trailWidth),
                    value: $settings.trailWidth,
                    in: TrailStyle.widthRange
                )
            }
            SettingsRow(OverlaySettingsText.accentToggleTitle) {
                Toggle(OverlaySettingsText.accentToggleTitle, isOn: usesAccent)
                    .toggleStyle(.switch)
            }
            SettingsRow(OverlaySettingsText.colorTitle) {
                ColorPicker(OverlaySettingsText.colorTitle, selection: color, supportsOpacity: false)
                    .disabled(settings.trailColor == .accent)
            }
        } header: {
            SettingsSectionHeader(
                title: OverlaySettingsText.trailSectionTitle,
                systemImage: OverlaySettingsText.trailSectionSymbol
            )
        }
    }
}

/// Minimum stroke segment before a direction counts: a logarithmic slider with the named steps, and a field
/// for exact pixels (issue #177). The slider keeps its value locally while it is dragged and writes the
/// setting only when the drag ends, so the settings file is not rewritten for every tick.
struct ToleranceSettingsSection: View {
    @Bindable var settings: SettingsModel
    /// Slider position while dragging; `nil` shows the stored value.
    @State private var sliderPosition: Double?

    private var shownPoints: Int {
        sliderPosition.map(DirectionTolerance.points(forSliderPosition:)) ?? settings.directionTolerance
    }

    private var slider: Binding<Double> {
        Binding(
            get: { sliderPosition ?? DirectionTolerance.sliderPosition(forPoints: settings.directionTolerance) },
            set: { sliderPosition = $0 }
        )
    }

    private func finishEditing(_ isEditing: Bool) {
        guard !isEditing, let position = sliderPosition else { return }
        settings.directionTolerance = DirectionTolerance.points(forSliderPosition: position)
        sliderPosition = nil
    }

    var body: some View {
        Section {
            SettingsRow(
                OverlaySettingsText.toleranceTitle,
                subtitle: OverlaySettingsText.toleranceSubtitle,
                reset: settings.resetAction(for: .directionTolerance)
            ) {
                HStack(spacing: 6) {
                    TextField(OverlaySettingsText.toleranceTitle, value: $settings.directionTolerance, format: .number)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 48)
                    Stepper(
                        OverlaySettingsText.toleranceTitle,
                        value: $settings.directionTolerance,
                        in: DirectionTolerance.range
                    )
                }
            }
            VStack(spacing: 2) {
                Slider(value: slider, in: 0...1, onEditingChanged: finishEditing)
                    .accessibilityLabel(OverlaySettingsText.toleranceTitle)
                    .accessibilityValue(OverlaySettingsText.toleranceText(points: shownPoints))
                GeometryReader { proxy in
                    ForEach(DirectionTolerance.Step.allCases, id: \.self) { step in
                        Text(OverlaySettingsText.stepTitle(step))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .position(
                                x: proxy.size.width * DirectionTolerance.sliderPosition(forPoints: step.points),
                                y: 8
                            )
                    }
                }
                .frame(height: 16)
                .accessibilityHidden(true)
                Text(OverlaySettingsText.toleranceText(points: shownPoints))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } header: {
            SettingsSectionHeader(
                title: OverlaySettingsText.recognitionSectionTitle,
                systemImage: OverlaySettingsText.recognitionSectionSymbol
            )
        }
    }
}
