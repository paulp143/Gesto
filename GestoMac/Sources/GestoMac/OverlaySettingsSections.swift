import GestoCore
import SwiftUI

/// Strings of the overlay sections in "Darstellung" (issue #177). Must equal the Linux
/// `AppearancePaneModel` literally; tests on both sides check the same texts.
enum OverlaySettingsText {
    static let hudSectionTitle = "HUD"
    static let hudSectionSymbol = "rectangle.on.rectangle"
    static var trailSectionTitle: String { Localization.text(de: "Linie", en: "Line") }
    static let trailSectionSymbol = "scribble"
    static var recognitionSectionTitle: String { Localization.text(de: "Erkennung", en: "Recognition") }
    static let recognitionSectionSymbol = "ruler"
    static let positionTitle = "Position"
    static var customPositionTitle: String { Localization.text(de: "Eigene Position", en: "Custom Position") }
    static var accentToggleTitle: String { Localization.text(de: "Akzentfarbe verwenden", en: "Use accent color") }
    static var colorTitle: String { Localization.text(de: "Farbe", en: "Color") }
    static var toleranceTitle: String { Localization.text(de: "Toleranz", en: "Tolerance") }
    static var toleranceSubtitle: String {
        Localization.text(
            de: "Strecke, die die Maus zurücklegen muss, bevor eine neue Richtung zählt. Kürzere Bewegungen gelten als Klick.",
            en: "Distance the mouse has to travel before a new direction counts. Shorter movements count as a click."
        )
    }
    /// Colour a custom line starts with when the user turns "Akzentfarbe verwenden" off.
    static let customColorStart: UInt32 = 0x3584E4

    static func presetTitle(_ preset: OverlayPreset) -> String {
        switch preset {
        case .bottomCenter: Localization.text(de: "Unten Mitte", en: "Bottom Center")
        case .center: Localization.text(de: "Mitte", en: "Center")
        case .topCenter: Localization.text(de: "Oben Mitte", en: "Top Center")
        case .topLeft: Localization.text(de: "Oben links", en: "Top Left")
        case .topRight: Localization.text(de: "Oben rechts", en: "Top Right")
        case .bottomLeft: Localization.text(de: "Unten links", en: "Bottom Left")
        case .bottomRight: Localization.text(de: "Unten rechts", en: "Bottom Right")
        case .pointer: Localization.text(de: "Am Zeiger", en: "At Pointer")
        }
    }

    static func stepTitle(_ step: DirectionTolerance.Step) -> String {
        switch step {
        case .low: Localization.text(de: "niedrig", en: "low")
        case .medium: Localization.text(de: "mittel", en: "medium")
        case .high: Localization.text(de: "hoch", en: "high")
        }
    }

    /// "Linienbreite: 4 px".
    static func trailWidthText(_ width: Int) -> String {
        Localization.text(de: "Linienbreite: \(width) px", en: "Line width: \(width) px")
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

/// Look of the line drawn during a gesture: width and colour (issue #177), and glow and arrow under
/// "Erweitert" (issue #306).
struct TrailSettingsSection: View {
    @Bindable var settings: SettingsModel
    /// The colour wheel reports every step of a drag; the colour is written once it rests.
    @State private var colorWriter = SettlingWriter<TrailColor>()

    private var usesAccent: Binding<Bool> {
        Binding(
            get: { (colorWriter.pending ?? settings.trailColor) == .accent },
            set: { usesAccent in
                // The switch decides now; a colour still waiting from the wheel must not override it.
                colorWriter.cancel()
                settings.trailColor = usesAccent ? .accent : .rgb(OverlaySettingsText.customColorStart)
            }
        )
    }

    private var color: Binding<Color> {
        Binding(
            get: { TrailColorConversion.color(colorWriter.pending ?? settings.trailColor) },
            set: { newColor in
                colorWriter.propose(TrailColorConversion.trailColor(from: newColor)) { settings.trailColor = $0 }
            }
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
            TrailEffectsDisclosure(settings: settings)
        } header: {
            SettingsSectionHeader(
                title: OverlaySettingsText.trailSectionTitle,
                systemImage: OverlaySettingsText.trailSectionSymbol
            )
        }
        .onDisappear { colorWriter.flush() }
    }
}

/// Minimum stroke segment before a direction counts: a logarithmic slider with the named steps, and a field
/// for exact pixels (issue #177). The slider keeps its value locally and writes the setting when a drag ends
/// or once the value rests (keyboard and VoiceOver never end a drag), so the settings file is not rewritten
/// for every step.
struct ToleranceSettingsSection: View {
    @Bindable var settings: SettingsModel
    /// Slider position not written yet.
    @State private var sliderWriter = SettlingWriter<Double>()
    /// The step the thumb is currently snapped to, so the haptic tick fires only when it falls onto one.
    @State private var snappedStep: DirectionTolerance.Step?
    /// A mouse drag is in progress. Only a drag snaps: keyboard and VoiceOver steps are smaller than the snap
    /// radius and would otherwise be pulled back onto the step they started on.
    @State private var isDragging = false

    private var shownPoints: Int {
        sliderWriter.pending.map(DirectionTolerance.points(forSliderPosition:)) ?? settings.directionTolerance
    }

    private var slider: Binding<Double> {
        Binding(
            get: { sliderWriter.pending ?? DirectionTolerance.sliderPosition(forPoints: settings.directionTolerance) },
            set: { position in
                guard isDragging else {
                    sliderWriter.propose(position) { settings.directionTolerance = DirectionTolerance.points(forSliderPosition: $0) }
                    return
                }
                let target = DirectionTolerance.snapTarget(forSliderPosition: position)
                // One tick each time the thumb falls onto a step, not on every move while it rests there.
                if target != nil, target != snappedStep {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                snappedStep = target
                sliderWriter.propose(DirectionTolerance.snappedPosition(position)) {
                    settings.directionTolerance = DirectionTolerance.points(forSliderPosition: $0)
                }
            }
        )
    }

    /// The field and the stepper write at once; a slider value still waiting must not override them.
    private var exactPoints: Binding<Int> {
        Binding(
            get: { settings.directionTolerance },
            set: { points in
                snappedStep = nil
                sliderWriter.cancel()
                settings.directionTolerance = points
            }
        )
    }

    private func finishEditing(_ isEditing: Bool) {
        isDragging = isEditing
        if !isEditing {
            snappedStep = nil
            sliderWriter.flush()
        }
    }

    var body: some View {
        Section {
            SettingsRow(
                OverlaySettingsText.toleranceTitle,
                subtitle: OverlaySettingsText.toleranceSubtitle,
                reset: settings.resetAction(for: .directionTolerance)
            ) {
                HStack(spacing: 6) {
                    TextField(OverlaySettingsText.toleranceTitle, value: exactPoints, format: .number)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 48)
                    Stepper(
                        OverlaySettingsText.toleranceTitle,
                        value: exactPoints,
                        in: DirectionTolerance.range
                    )
                }
            }
            VStack(spacing: 2) {
                // A bare `Slider` directly in a grouped `Form` row is moved into the trailing value column
                // (the label column stays empty), so it no longer spans the width the step labels below are
                // positioned against. Wrapping it in a stack keeps it at the full row width.
                HStack(spacing: 0) {
                    Slider(value: slider, in: 0...1, onEditingChanged: finishEditing)
                        .labelsHidden()
                        .accessibilityLabel(OverlaySettingsText.toleranceTitle)
                        .accessibilityValue(OverlaySettingsText.toleranceText(points: shownPoints))
                }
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
        .onDisappear { sliderWriter.flush() }
    }
}
