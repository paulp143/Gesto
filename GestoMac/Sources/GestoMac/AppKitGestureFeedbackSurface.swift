import AppKit
import GestoCore

/// AppKit implementation of `GestureFeedbackSurface`. Creates its panels on the first visible
/// stroke and only hides them afterwards, so an idle Gesto has no feedback windows on screen.
@MainActor
final class AppKitGestureFeedbackSurface: GestureFeedbackSurface {
    private(set) var trailPanel: OverlayPanel?
    private(set) var hudPanel: OverlayPanel?
    private(set) var trailLayer: CAShapeLayer?
    /// HUD position and trail look (issue #177). Set by `AppDelegate` when settings change, never read from
    /// `GestoSettings` here, so a stroke costs nothing extra.
    var appearance: FeedbackAppearance = .default {
        didSet { customTrailColor = TrailColorConversion.cgColor(appearance.trailColor) }
    }
    /// `appearance.trailColor` converted once; `nil` means the system accent colour (issue #177).
    private var customTrailColor: CGColor?
    /// Start of the current stroke in AppKit screen coordinates; `nil` outside a stroke. "At the pointer"
    /// positions the HUD here and keeps it there for the whole stroke (issue #177).
    private var strokeOrigin: CGPoint?
    private(set) var hudLabel: NSTextField?
    /// Hint lines below the arrows (issue #27), created once with the HUD panel.
    private(set) var hudHintLabels: [NSTextField] = []
    /// Height of the primary screen, the reference for the y-flip. Set on each stroke.
    private var primaryScreenHeight: CGFloat = 0
    /// Visible frame of the stroke's screen, minus Dock and menu bar. `.zero` before a stroke.
    private var hudVisibleFrame: CGRect = .zero

    private static let hudFontSize: CGFloat = 28
    private static let hudPaddingX: CGFloat = 16
    private static let hudPaddingY: CGFloat = 10
    private static let hudMinimumWidth: CGFloat = 64
    private static let hudCornerRadius: CGFloat = 12
    private static let hudHintFontSize: CGFloat = 15
    private static let hudHintSpacing: CGFloat = 4

    func beginStroke(at origin: GesturePoint) {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return }
        primaryScreenHeight = primary.frame.height
        let originOnScreen = OverlayGeometry.appKitPoint(origin, primaryScreenHeight: primaryScreenHeight)
        strokeOrigin = originOnScreen
        guard let index = OverlayGeometry.indexOfScreen(
            containing: originOnScreen,
            in: screens.map(\.frame)
        ) else { return }
        let screen = screens[index]

        let panel = trailPanel ?? makeTrailPanel()
        if panel.frame != screen.frame {
            panel.setFrame(screen.frame, display: false)
        }
        if let layer = trailLayer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.frame = CGRect(origin: .zero, size: screen.frame.size)
            layer.contentsScale = screen.backingScaleFactor
            layer.lineWidth = appearance.trailWidth
            layer.strokeColor = customTrailColor
                ?? NSColor.controlAccentColor.withAlphaComponent(TrailStyle.opacity).cgColor
            CATransaction.commit()
        }
        panel.orderFrontRegardless()
        hudVisibleFrame = screen.visibleFrame
    }

    /// Replaces the trail path. Takes the points by value and keeps no reference to them.
    func setTrail(_ points: [GesturePoint]) {
        guard let panel = trailPanel, let layer = trailLayer else { return }
        let path = CGMutablePath()
        for (index, point) in points.enumerated() {
            let local = OverlayGeometry.localPoint(point, primaryScreenHeight: primaryScreenHeight, in: panel.frame)
            if index == 0 {
                path.move(to: local)
            } else {
                path.addLine(to: local)
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.path = path
        CATransaction.commit()
    }

    func setHUDText(_ text: String, hints: [String]) {
        // Nothing is shown before the first stroke has told us which screen to use.
        guard hudVisibleFrame != .zero else { return }
        // A hint outside a stroke (issue #77 quit confirmation, #80 "app not available") has no stroke
        // origin: it appears on the screen with the pointer, and at the pointer for "at the pointer".
        let pointer = strokeOrigin ?? NSEvent.mouseLocation
        if strokeOrigin == nil {
            let screens = NSScreen.screens
            if let index = OverlayGeometry.indexOfScreen(containing: pointer, in: screens.map(\.frame)) {
                hudVisibleFrame = screens[index].visibleFrame
            }
        }
        let panel = hudPanel ?? makeHUDPanel()
        guard let label = hudLabel else { return }
        label.stringValue = text
        // sizeThatFits includes NSTextFieldCell's horizontal padding; intrinsicContentSize omits it
        // and would make label frames ~4 pt too narrow, causing tail truncation ("…").
        let unconstrained = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        var hintSizes: [CGSize] = []
        hintSizes.reserveCapacity(hudHintLabels.count)
        for (index, hintLabel) in hudHintLabels.enumerated() {
            if index < hints.count {
                hintLabel.stringValue = hints[index]
                hintLabel.isHidden = false
                hintSizes.append(hintLabel.sizeThatFits(unconstrained))
            } else {
                hintLabel.isHidden = true
            }
        }
        let layout = OverlayGeometry.hudLayout(
            titleSize: label.sizeThatFits(unconstrained),
            hintSizes: hintSizes,
            paddingX: Self.hudPaddingX,
            paddingY: Self.hudPaddingY,
            hintSpacing: Self.hudHintSpacing,
            minimumWidth: Self.hudMinimumWidth,
            // Clamped to the visible screen width so oversized titles/hints truncate with padding.
            maximumWidth: hudVisibleFrame.width
        )
        label.frame = layout.titleFrame
        for (index, frame) in layout.hintFrames.enumerated() {
            hudHintLabels[index].frame = frame
        }
        panel.setFrame(
            OverlayGeometry.overlayFrame(
                contentSize: layout.contentSize,
                position: appearance.hudPosition,
                pointer: pointer,
                in: hudVisibleFrame
            ),
            display: true
        )
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    func hideTrail() {
        if let layer = trailLayer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.path = nil
            CATransaction.commit()
        }
        trailPanel?.orderOut(nil)
    }

    func hideHUD() {
        hudPanel?.orderOut(nil)
        // The stroke is over for good once its HUD is gone; hideTrail leaves it for the linger after the stroke.
        strokeOrigin = nil
    }

    private func makeTrailPanel() -> OverlayPanel {
        let panel = OverlayPanel.make(contentRect: .zero)
        let layer = CAShapeLayer()
        layer.fillColor = nil
        // Initial value only: beginStroke applies `appearance.trailWidth` (issue #177).
        layer.lineWidth = CGFloat(TrailStyle.defaultWidth)
        layer.lineCap = .round
        layer.lineJoin = .round
        // Path, bounds, position and colours change without the default implicit animations.
        layer.actions = [
            "path": NSNull(),
            "bounds": NSNull(),
            "position": NSNull(),
            "strokeColor": NSNull(),
            "contentsScale": NSNull(),
        ]
        panel.contentView?.layer?.addSublayer(layer)
        trailPanel = panel
        trailLayer = layer
        return panel
    }

    private func makeHUDPanel() -> OverlayPanel {
        let panel = OverlayPanel.make(contentRect: .zero)
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = Self.hudMaskImage
        effect.autoresizingMask = [.width, .height]

        let label = NSTextField(labelWithString: "")
        label.font = .monospacedSystemFont(ofSize: Self.hudFontSize, weight: .semibold)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.setAccessibilityElement(false)
        effect.addSubview(label)

        var hintLabels: [NSTextField] = []
        for _ in 0..<GestureFeedbackController.maximumHints {
            let hint = NSTextField(labelWithString: "")
            hint.font = .monospacedSystemFont(ofSize: Self.hudHintFontSize, weight: .regular)
            hint.textColor = .secondaryLabelColor
            hint.lineBreakMode = .byTruncatingTail
            hint.setAccessibilityElement(false)
            hint.isHidden = true
            effect.addSubview(hint)
            hintLabels.append(hint)
        }

        panel.contentView = effect
        hudPanel = panel
        hudLabel = label
        hudHintLabels = hintLabels
        return panel
    }

    /// Rounded mask for the HUD background, built once. Stretchable through cap insets.
    private static let hudMaskImage: NSImage = OverlayPanel.roundedMaskImage(cornerRadius: hudCornerRadius)
}
