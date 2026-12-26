import AppKit
import GestoCore
import SwiftUI

/// HUD position and trail look, derived once per settings change (issue #177, glow and arrow #306). The overlay
/// surfaces read this value, never `GestoSettings`, so nothing is decoded or computed while a stroke is drawn.
struct FeedbackAppearance: Equatable {
    let hudPosition: OverlayPosition
    let trailWidth: CGFloat
    let trailColor: TrailColor
    let trailEffects: TrailEffects

    init(_ settings: GestoSettings) {
        hudPosition = settings.hudPosition
        trailWidth = CGFloat(settings.trailStyle.width)
        trailColor = settings.trailStyle.color
        trailEffects = settings.trailEffects
    }

    static let `default` = FeedbackAppearance(.default)
}

/// Conversions between `TrailColor` and the colour types of AppKit and SwiftUI (issue #177).
enum TrailColorConversion {
    /// sRGB `CGColor` with `opacity`; `nil` for `.accent`, which the surface resolves per stroke from the
    /// system accent colour (it can change while Gesto runs).
    static func cgColor(_ color: TrailColor, opacity: Double = TrailStyle.opacity) -> CGColor? {
        guard case .rgb(let value) = color else { return nil }
        return CGColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: CGFloat(opacity)
        )
    }

    /// sRGB components of `color`, each rounded to 8 bit. `.accent` if the colour cannot be converted.
    static func trailColor(from color: Color) -> TrailColor {
        guard let srgb = NSColor(color).usingColorSpace(.sRGB) else { return .accent }
        func byte(_ component: CGFloat) -> UInt32 {
            UInt32(min(max((component * 255).rounded(), 0), 255))
        }
        return .rgb(masking: byte(srgb.redComponent) << 16 | byte(srgb.greenComponent) << 8 | byte(srgb.blueComponent))
    }

    /// What a colour reported by the picker changes `current` to, or `nil` for nothing. While the line follows
    /// the accent colour, the picker shows it and may report it back (open colour panel); that is no choice and
    /// must not turn it into a fixed colour.
    static func pickedColor(_ color: Color, current: TrailColor) -> TrailColor? {
        let picked = trailColor(from: color)
        if current == .accent, picked == trailColor(from: self.color(.accent)) { return nil }
        return picked
    }

    /// SwiftUI colour for pickers: `.accent` becomes the system accent colour.
    static func color(_ color: TrailColor) -> Color {
        guard case .rgb(let value) = color else { return .accentColor }
        return Color(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
