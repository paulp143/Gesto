import GestoCore

/// Texts, indices and conversions of the "Darstellung" tab of the Linux settings window (issue #177). Pure,
/// so the tab is tested without GTK. The texts equal the macOS pane's `OverlaySettingsText` literally.
public enum AppearancePaneModel {
    public static let hudSectionTitle = "HUD"
    public static let trailSectionTitle = "Linie"
    public static let helpBarSectionTitle = "Hilfeleiste"
    public static let recognitionSectionTitle = "Erkennung"
    public static let positionTitle = "Position"
    public static let previewHint = "Ziehe die Fläche an die gewünschte Stelle."
    public static let customPositionTitle = "Eigene Position"
    public static let accentToggleTitle = "Akzentfarbe verwenden"
    public static let colorTitle = "Farbe"
    public static let toleranceTitle = "Toleranz"
    public static let toleranceSubtitle =
        "Strecke, die die Maus zurücklegen muss, bevor eine neue Richtung zählt. Kürzere Bewegungen gelten als Klick."
    /// Shown above the greyed-out sections: no HUD, trail or help bar exists under Wayland.
    public static let waylandHint =
        "Unter Wayland erscheinen kein HUD, keine Linie und keine Hilfeleiste. Diese Einstellungen wirken nur unter X11."

    /// Size of the preview in pixels; shared with macOS through GestoCore.
    public static let previewWidth = Int(OverlayPreviewGeometry.width)
    public static let previewHeight = Int(OverlayPreviewGeometry.height)

    /// The preset titles in `OverlayPreset.allCases` order, then "Eigene Position" for a dragged position.
    public static let presetTitles: [String] = OverlayPreset.allCases.map(presetTitle) + [customPositionTitle]

    private static func presetTitle(_ preset: OverlayPreset) -> String {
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
        case .low: "niedrig"
        case .medium: "mittel"
        case .high: "hoch"
        }
    }

    /// "Linienbreite: 4 px".
    public static func trailWidthText(_ width: Int) -> String {
        "Linienbreite: \(width) px"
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
