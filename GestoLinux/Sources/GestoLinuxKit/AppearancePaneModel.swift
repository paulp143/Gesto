import GestoCore

/// Texts, indices and conversions of the "Darstellung" tab of the Linux settings window (issue #177). Pure,
/// so the tab is tested without GTK. The texts equal the macOS pane's `OverlaySettingsText` literally.
public enum AppearancePaneModel {
    public static let hudSectionTitle = "HUD"
    public static var trailSectionTitle: String { Localization.text(de: "Linie", en: "Line") }
    public static var helpBarSectionTitle: String { Localization.text(de: "Hilfeleiste", en: "Help Bar") }
    public static var recognitionSectionTitle: String { Localization.text(de: "Erkennung", en: "Recognition") }
    public static let positionTitle = "Position"
    public static var previewHint: String {
        Localization.text(
            de: "Ziehe die Fläche an die gewünschte Stelle.",
            en: "Drag the area to the position you want."
        )
    }
    public static var customPositionTitle: String { Localization.text(de: "Eigene Position", en: "Custom Position") }
    public static var colorTitle: String { Localization.text(de: "Farbe", en: "Color") }
    public static var toleranceTitle: String { Localization.text(de: "Toleranz", en: "Tolerance") }
    public static var toleranceSubtitle: String {
            Localization.text(
                de: "Strecke, die die Maus zurücklegen muss, bevor eine neue Richtung zählt. Kürzere Bewegungen gelten als Klick.",
                en: "Distance the mouse has to travel before a new direction counts. Shorter movements count as a click."
            )
    }
    /// Shown above the greyed-out sections of a Wayland session without GNOME, which has no HUD, trail or help bar.
    public static var waylandHint: String {
            Localization.text(
                de: "Unter Wayland erscheinen HUD, Linie und Hilfeleiste nur mit GNOME. Hier wirken diese Einstellungen nur unter X11.",
                en: "Under Wayland the HUD, line and help bar need GNOME. Here these settings only take effect under X11."
            )
    }

    /// Size of the preview in pixels; shared with macOS through GestoCore.
    public static let previewWidth = Int(OverlayPreviewGeometry.width)
    public static let previewHeight = Int(OverlayPreviewGeometry.height)

    /// The preset titles in `OverlayPreset.allCases` order, then "Eigene Position" for a dragged position.
    public static let presetTitles: [String] = OverlayPreset.allCases.map(presetTitle) + [customPositionTitle]

    private static func presetTitle(_ preset: OverlayPreset) -> String {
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

    /// Index into `presetTitles` for `position`; a custom (dragged) position gives the last index.
    public static func selectedIndex(for position: OverlayPosition) -> Int {
        OverlayPreset.matching(position).flatMap { OverlayPreset.allCases.firstIndex(of: $0) }
            ?? OverlayPreset.allCases.count
    }

    /// The position a dropdown index stands for, or `nil` for the custom entry and anything out of range
    /// (selecting "Eigene Position" changes nothing).
    public static func position(forIndex index: Int) -> OverlayPosition? {
        guard OverlayPreset.allCases.indices.contains(index) else { return nil }
        return OverlayPreset.allCases[index].position
    }

    public static func stepTitle(_ step: DirectionTolerance.Step) -> String {
        switch step {
        case .low: Localization.text(de: "niedrig", en: "low")
        case .medium: Localization.text(de: "mittel", en: "medium")
        case .high: Localization.text(de: "hoch", en: "high")
        }
    }

    // Advanced line settings (issue #350): the texts of macOS `TrailEffectsText`.
    public static var advancedTitle: String { Localization.text(de: "Erweitert", en: "Advanced") }
    public static var glowTitle: String { Localization.text(de: "Leuchten", en: "Glow") }
    public static var glowSubtitle: String {
        Localization.text(de: "Weicher Schein unter der Linie.", en: "Soft glow beneath the line.")
    }
    public static var arrowTitle: String { Localization.text(de: "Pfeil an der Spitze", en: "Arrow at the tip") }
    public static var arrowSubtitle: String {
        Localization.text(de: "Zeigt die Richtung der Bewegung.", en: "Shows the direction of movement.")
    }
    public static var arrowSizeTitle: String { Localization.text(de: "Pfeilgröße", en: "Arrow size") }

    /// "120 %" (German, with a space) or "120%" (English).
    public static func percentText(_ percent: Int) -> String {
        Localization.text(de: "\(percent) %", en: "\(percent)%")
    }

    /// The arrow size scale counts in tens of percent.
    public static let arrowScaleSteps =
        TrailEffects.arrowScaleRange.lowerBound / TrailEffects.arrowScaleStep
        ... TrailEffects.arrowScaleRange.upperBound / TrailEffects.arrowScaleStep

    public static func arrowPercent(forStep step: Int) -> Int { step * TrailEffects.arrowScaleStep }

    public static func arrowStep(forPercent percent: Int) -> Int {
        Int((Double(percent) / Double(TrailEffects.arrowScaleStep)).rounded())
    }

    /// What a colour reported by the colour button changes `current` to, or `nil` for nothing. While the line
    /// follows the accent colour, the button shows it; confirming the dialog unchanged must not store it.
    public static func pickedColor(_ rgb: UInt32, current: TrailColor) -> TrailColor? {
        let picked = TrailColor.rgb(masking: rgb)
        if current == .accent, picked == .rgb(AgentOverlayLayout.defaultTrailColor) { return nil }
        return picked
    }

    /// "Linienbreite: 4 px".
    public static func trailWidthText(_ width: Int) -> String {
        Localization.text(de: "Linienbreite: \(width) px", en: "Line width: \(width) px")
    }

    /// "20 px (mittel)" for a named step, "25 px" otherwise.
    public static func toleranceText(points: Int) -> String {
        guard let step = DirectionTolerance.step(forPoints: points) else { return "\(points) px" }
        return "\(points) px (\(stepTitle(step)))"
    }

    /// Range of the GTK scale: the logarithmic slider position in thousandths.
    public static let scaleRange = 0...1000

    /// Scale value for `points`: the slider position of GestoCore in thousandths.
    public static func scaleValue(forPoints points: Int) -> Int {
        Int((DirectionTolerance.sliderPosition(forPoints: points) * 1000).rounded())
    }

    /// Points for a scale value (inverse of `scaleValue(forPoints:)`).
    public static func points(forScaleValue value: Int) -> Int {
        DirectionTolerance.points(forSliderPosition: Double(value) / 1000)
    }

    /// The placeholder in the preview (whole pixels), and whether it stands for "at the pointer".
    public static func previewBox(
        position: OverlayPosition,
        kind: OverlayPreviewGeometry.Kind
    ) -> (x: Int, y: Int, width: Int, height: Int, atPointer: Bool) {
        let box = OverlayPreviewGeometry.placeholder(for: position, kind: kind)
        return (
            Int(box.x.rounded(.down)),
            Int(box.y.rounded(.down)),
            Int(box.width.rounded()),
            Int(box.height.rounded()),
            position == .pointer
        )
    }

    /// The position for a placeholder dropped with its top-left corner at (`boxX`, `boxY`).
    public static func committedPoint(boxX: Int, boxY: Int, kind: OverlayPreviewGeometry.Kind) -> RelativePoint {
        OverlayPreviewGeometry.committedPoint(x: Double(boxX), y: Double(boxY), kind: kind)
    }
}
