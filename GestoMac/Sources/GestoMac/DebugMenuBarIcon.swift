#if DEBUG
import AppKit
import GestoCore

/// Debug builds only: the menu-bar symbol drawn in orange, so a Debug build is never mistaken for
/// the installed release. `MenuBarExtra` ignores SwiftUI color modifiers on its label and draws
/// template images in the menu-bar color; a non-template `NSImage` keeps its own color.
@MainActor
enum DebugMenuBarIcon {
    /// Matches the orange Debug app icon (AppIcon-Debug).
    static let tint: NSColor = .systemOrange

    /// Orange, non-template copy of the SF Symbol, or `nil` if the symbol does not exist.
    static func image(symbolName: String) -> NSImage? {
        guard let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil),
              let colored = symbol.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [tint])) else {
            return nil
        }
        colored.isTemplate = false
        return colored
    }

    /// VoiceOver label: "Gesto Debug, " + status text.
    static func accessibilityLabel(for status: GestureInputStatus) -> String {
        "Gesto Debug, " + GestureStatusPresentation.text(for: status)
    }
}
#endif
