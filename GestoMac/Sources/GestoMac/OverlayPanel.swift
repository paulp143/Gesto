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
}
