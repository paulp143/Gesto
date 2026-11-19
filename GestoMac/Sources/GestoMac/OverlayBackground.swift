import AppKit

/// Builds the background view of an overlay panel around a content container that survives
/// material changes (issues #38, #39).
@MainActor
enum OverlayBackground {
    /// A background for `material` that embeds `content` filling its bounds.
    /// `.visualEffect`: NSVisualEffectView (.hudWindow, .behindWindow, .active) with
    /// `visualEffectMask()` as `maskImage`, `content` as subview. `.liquidGlass`: NSGlassEffectView
    /// (style .regular, `cornerRadius`, no tint) with `content` as `contentView`; falls back to
    /// `.visualEffect` before macOS 26.
    static func make(
        _ material: OverlayMaterial,
        embedding content: NSView,
        cornerRadius: CGFloat,
        visualEffectMask: () -> NSImage
    ) -> NSView {
        let background: NSView
        if material == .liquidGlass, #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = cornerRadius
            glass.tintColor = nil
            glass.contentView = content
            background = glass
        } else {
            let effect = NSVisualEffectView()
            effect.material = .hudWindow
            effect.blendingMode = .behindWindow
            effect.state = .active
            effect.maskImage = visualEffectMask()
            effect.addSubview(content)
            background = effect
        }
        background.autoresizingMask = [.width, .height]
        content.frame = background.bounds
        content.autoresizingMask = [.width, .height]
        return background
    }

    /// Takes `content` out of `background`: clears `NSGlassEffectView.contentView` first, then
    /// removes `content` from its superview. Safe for `nil` and for a background that does not hold it.
    static func detach(_ content: NSView, from background: NSView?) {
        if #available(macOS 26, *), let glass = background as? NSGlassEffectView, glass.contentView === content {
            glass.contentView = nil
        }
        content.removeFromSuperview()
    }
}
