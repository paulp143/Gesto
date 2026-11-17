import AppKit

/// Click-through, non-activating overlay panel for the feedback trail and HUD. Never becomes key
/// or main, so it does not take focus from the app the user is working in.
@MainActor
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Borderless, clear, click-through, on all Spaces and over full-screen apps.
    static func make(contentRect: CGRect) -> OverlayPanel {
        let panel = OverlayPanel(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        // Gesto is an accessory app and is never active; the panel must stay visible anyway.
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle, .transient]
        panel.animationBehavior = .none
        panel.isExcludedFromWindowsMenu = true
        panel.contentView?.wantsLayer = true
        panel.setAccessibilityElement(false)
        return panel
    }

    /// Black rounded rectangle for `NSVisualEffectView.maskImage`, stretchable through cap insets.
    static func roundedMaskImage(cornerRadius: CGFloat) -> NSImage {
        let size = NSSize(width: cornerRadius * 2 + 1, height: cornerRadius * 2 + 1)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: cornerRadius, left: cornerRadius, bottom: cornerRadius, right: cornerRadius)
        image.resizingMode = .stretch
        return image
    }
}
