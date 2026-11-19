import Foundation

/// Background material of the help bar and the app menu ring (issues #38, #39). Pure decision,
/// testable on any OS.
enum OverlayMaterial: Equatable, Sendable {
    /// `NSGlassEffectView` (macOS 26 and newer).
    case liquidGlass
    /// `NSVisualEffectView` with `.hudWindow` behind the window, as before #39.
    case visualEffect

    /// Liquid Glass only when the user wants it and the system has it.
    static func resolve(enabled: Bool, isSupported: Bool) -> OverlayMaterial {
        enabled && isSupported ? .liquidGlass : .visualEffect
    }

    /// `true` on macOS 26 and newer. Evaluated once; the only policy availability check of the feature.
    static let isLiquidGlassSupported: Bool = {
        if #available(macOS 26, *) { return true } else { return false }
    }()
}
