import AppKit
import GestoCore

/// AppKit implementation of `GestureFeedbackSurface`. Creates its panels on the first visible
/// stroke and only hides them afterwards, so an idle Gesto has no feedback windows on screen.
@MainActor
final class AppKitGestureFeedbackSurface: GestureFeedbackSurface {
    private(set) var trailPanel: OverlayPanel?
    private(set) var hudPanel: OverlayPanel?
    private(set) var trailLayer: CAShapeLayer?
    /// Holds line and arrow and carries their transparency, so their overlap is not darker than the line.
    private(set) var strokeGroup: CALayer?
    /// Blurred glow below the line (issue #304): draws nothing itself, only a shadow of `shadowPath`, the
    /// outline of the whole trail. One blur pass for the whole trail; hidden while glow is off.
    private(set) var glowLayer: CAShapeLayer?
    /// Filled arrow head at the tip (issue #303), above the line. Hidden while the arrow is off.
    private(set) var arrowLayer: CAShapeLayer?
    /// The arrow of the current stroke; its heading stays while no new one can be measured.
    private var arrow: TrailArrow?
    /// HUD position and trail look (issue #177). Set by `AppDelegate` when settings change, never read from
    /// `GestoSettings` here, so a stroke costs nothing extra.
    var appearance: FeedbackAppearance = .default {
        didSet {
            customColor = TrailColorConversion.cgColor(appearance.trailColor, opacity: 1)
            applyEffectVisibility()
        }
    }
    /// `appearance.trailColor` converted once, opaque, for line, arrow and glow; `nil` means the system
    /// accent colour (issue #177).
    private var customColor: CGColor?
    /// Width of the blurred outline as a multiple of the line width.
    static let glowOutlineFactor: CGFloat = 1.5
    /// Blur radius: `max(glowMinimumRadius, glowRadiusFactor · line width)`.
    static let glowRadiusFactor: CGFloat = 2
    static let glowMinimumRadius: CGFloat = 4
    static let glowOpacity: Float = 0.8
    /// Start of the current stroke in AppKit screen coordinates; `nil` outside a stroke. "At the pointer"
    /// positions the HUD here and keeps it there for the whole stroke (issue #177).
    private var strokeOrigin: CGPoint?
    private(set) var hudLabel: NSTextField?
    /// Hint lines below the arrows (issue #27), created once with the HUD panel.
    private(set) var hudHintLabels: [NSTextField] = []
    /// Gesture symbol of the first HUD row (issue #305) for one or two directions; hidden otherwise.
    private(set) var hudSymbolView: NSImageView?
    /// Action name right of the symbol or arrow text (issue #305); hidden for unbound gestures.
    private(set) var hudNameLabel: NSTextField?
    /// Symbols already drawn in this process, one per gesture (issue #305).
    private var symbolImages: [Gesture: NSImage] = [:]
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
    private static let hudNameFontSize: CGFloat = 22
    private static let hudSymbolSpacing: CGFloat = 10
    /// Size proposal for measuring text without a width or height limit. `sizeThatFits` includes the
    /// cell's horizontal padding, which `intrinsicContentSize` omits (that would clip the tail).
    private static let unconstrained = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

    func beginStroke(at origin: GesturePoint) {
        arrow = nil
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
            let color = customColor ?? NSColor.controlAccentColor.withAlphaComponent(1).cgColor
            let bounds = CGRect(origin: .zero, size: screen.frame.size)
            strokeGroup?.frame = bounds
            for effectLayer in [glowLayer, layer, arrowLayer].compactMap({ $0 }) {
                effectLayer.frame = bounds
                effectLayer.contentsScale = screen.backingScaleFactor
            }
            layer.lineWidth = appearance.trailWidth
            layer.strokeColor = color
            glowLayer?.shadowColor = color
            glowLayer?.shadowRadius = max(Self.glowMinimumRadius, appearance.trailWidth * Self.glowRadiusFactor)
            arrowLayer?.fillColor = color
            CATransaction.commit()
        }
        panel.orderFrontRegardless()
        hudVisibleFrame = screen.visibleFrame
    }

    /// Replaces the trail path, the glow and the arrow head. Takes the points by value and keeps no reference to them.
    func setTrail(_ points: [GesturePoint]) {
        guard let panel = trailPanel, let layer = trailLayer else { return }
        let effects = appearance.trailEffects
        arrow = effects.showsArrow
            ? TrailArrow(
                points: points, lineWidth: Double(appearance.trailWidth), scale: effects.arrowScale,
                previousHeading: arrow?.heading
            )
            : nil
        let frame = panel.frame
        let height = primaryScreenHeight
        func local(_ point: GesturePoint) -> CGPoint {
            OverlayGeometry.localPoint(point, primaryScreenHeight: height, in: frame)
        }
        let path = CGMutablePath()
        var index = 0
        while index < points.count {
            let point = local(points[index])
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
            index += 1
        }
        var arrowPath: CGMutablePath?
        if let arrow {
            // This corner order winds like the line outline, so the glow has no hole where they overlap.
            let triangle = CGMutablePath()
            triangle.move(to: local(arrow.tip))
            triangle.addLine(to: local(arrow.baseLeft))
            triangle.addLine(to: local(arrow.baseRight))
            triangle.closeSubpath()
            arrowPath = triangle
        }
        var glowOutline: CGPath?
        if effects.showsGlow, glowLayer != nil, !path.isEmpty {
            // One outline for the whole trail; the shadow blurs it once (issue #304). O(n) in the points.
            let outline = CGMutablePath()
            outline.addPath(path.copy(
                strokingWithWidth: appearance.trailWidth * Self.glowOutlineFactor,
                lineCap: .round,
                lineJoin: .round,
                miterLimit: 10
            ))
            if let arrowPath { outline.addPath(arrowPath) }
            glowOutline = outline
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.path = path
        glowLayer?.shadowPath = glowOutline
        arrowLayer?.path = arrowPath
        CATransaction.commit()
    }

    func setHUDText(_ text: String, hints: [String]) {
        guard let panel = prepareHUDPanel(), let label = hudLabel else { return }
        hudSymbolView?.isHidden = true
        hudNameLabel?.isHidden = true
        label.isHidden = false
        label.stringValue = text
        layoutHUD(panel, titleSize: label.sizeThatFits(Self.unconstrained), hints: hints) { label.frame = $0 }
    }

    func setHUDGesture(_ gesture: Gesture, name: String?, hints: [String]) {
        guard let panel = prepareHUDPanel(),
              let label = hudLabel,
              let symbolView = hudSymbolView,
              let nameLabel = hudNameLabel else { return }
        let leadingSize: CGSize
        let leadingView: NSView
        if let image = symbolImage(for: gesture) {
            symbolView.image = image
            symbolView.isHidden = false
            label.isHidden = true
            leadingSize = image.size
            leadingView = symbolView
        } else {
            label.stringValue = gesture.description
            label.isHidden = false
            symbolView.isHidden = true
            leadingSize = label.sizeThatFits(Self.unconstrained)
            leadingView = label
        }
        var nameSize: CGSize?
        if let name {
            nameLabel.stringValue = name
            nameLabel.isHidden = false
            nameSize = nameLabel.sizeThatFits(Self.unconstrained)
        } else {
            nameLabel.isHidden = true
        }
        let rowSize = OverlayGeometry.hudGestureRowSize(
            leadingSize: leadingSize, nameSize: nameSize, spacing: Self.hudSymbolSpacing
        )
        layoutHUD(panel, titleSize: rowSize, hints: hints) { rowFrame in
            let frames = OverlayGeometry.hudGestureRowFrames(
                in: rowFrame, leadingSize: leadingSize, nameSize: nameSize, spacing: Self.hudSymbolSpacing
            )
            leadingView.frame = frames.leading
            nameLabel.frame = frames.name ?? .zero
        }
    }

    /// Cached symbol for gestures with one or two directions; `nil` for longer ones (arrow text).
    private func symbolImage(for gesture: Gesture) -> NSImage? {
        guard gesture.directions.count <= GestureGlyph.maximumDirections else { return nil }
        if let cached = symbolImages[gesture] { return cached }
        guard let image = HUDGestureSymbol.image(for: gesture) else { return nil }
        symbolImages[gesture] = image
        return image
    }

    /// Positions the HUD on the stroke's screen and returns its panel, or `nil` before the first stroke
    /// has told us which screen to use. A hint outside a stroke has no stroke origin.
    private func prepareHUDPanel() -> OverlayPanel? {
        guard hudVisibleFrame != .zero else { return nil }
        // A hint outside a stroke (issue #77 quit confirmation, #80 "app not available") has no stroke
        // origin: it appears on the screen with the pointer, and at the pointer for "at the pointer".
        if strokeOrigin == nil {
            let screens = NSScreen.screens
            if let index = OverlayGeometry.indexOfScreen(containing: NSEvent.mouseLocation, in: screens.map(\.frame)) {
                hudVisibleFrame = screens[index].visibleFrame
            }
        }
        return hudPanel ?? makeHUDPanel()
    }

    /// Lays out the title row and the hint lines, then places the panel. `placeTitle` gets the title frame.
    private func layoutHUD(
        _ panel: OverlayPanel,
        titleSize: CGSize,
        hints: [String],
        placeTitle: (CGRect) -> Void
    ) {
        let pointer = strokeOrigin ?? NSEvent.mouseLocation
        var hintSizes: [CGSize] = []
        hintSizes.reserveCapacity(hudHintLabels.count)
        for (index, hintLabel) in hudHintLabels.enumerated() {
            if index < hints.count {
                hintLabel.stringValue = hints[index]
                hintLabel.isHidden = false
                hintSizes.append(hintLabel.sizeThatFits(Self.unconstrained))
            } else {
                hintLabel.isHidden = true
            }
        }
        let layout = OverlayGeometry.hudLayout(
            titleSize: titleSize,
            hintSizes: hintSizes,
            paddingX: Self.hudPaddingX,
            paddingY: Self.hudPaddingY,
            hintSpacing: Self.hudHintSpacing,
            minimumWidth: Self.hudMinimumWidth,
            // Clamped to the visible screen width so oversized titles/hints truncate with padding.
            maximumWidth: hudVisibleFrame.width
        )
        placeTitle(layout.titleFrame)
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
            glowLayer?.shadowPath = nil
            arrowLayer?.path = nil
            CATransaction.commit()
        }
        arrow = nil
        trailPanel?.orderOut(nil)
    }

    func hideHUD() {
        hudPanel?.orderOut(nil)
        // The stroke is over for good once its HUD is gone; hideTrail leaves it for the linger after the stroke.
        strokeOrigin = nil
    }

    /// Shows or hides glow and arrow at once, also in the middle of a stroke (issue #304: no restart).
    private func applyEffectVisibility() {
        let effects = appearance.trailEffects
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let glowLayer {
            glowLayer.isHidden = !effects.showsGlow
            if !effects.showsGlow { glowLayer.shadowPath = nil }
        }
        // Without the arrow nothing overlaps the line, and the group needs no offscreen pass.
        strokeGroup?.allowsGroupOpacity = effects.showsArrow
        if let arrowLayer {
            arrowLayer.isHidden = !effects.showsArrow
            if !effects.showsArrow {
                arrowLayer.path = nil
                arrow = nil
            }
        }
        CATransaction.commit()
    }

    private func makeTrailPanel() -> OverlayPanel {
        let panel = OverlayPanel.make(contentRect: .zero)
        // Glow: only a shadow of `shadowPath`, no fill and no stroke of its own (issue #304).
        let glow = CAShapeLayer()
        glow.fillColor = nil
        glow.strokeColor = nil
        glow.shadowOffset = .zero
        glow.shadowOpacity = Self.glowOpacity
        glow.actions = [
            "path": NSNull(),
            "bounds": NSNull(),
            "position": NSNull(),
            "contentsScale": NSNull(),
            "hidden": NSNull(),
            "shadowPath": NSNull(),
            "shadowColor": NSNull(),
            "shadowRadius": NSNull(),
        ]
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
            "hidden": NSNull(),
        ]
        // Arrow head above the line (issue #303).
        let arrow = CAShapeLayer()
        arrow.strokeColor = nil
        arrow.actions = [
            "path": NSNull(),
            "bounds": NSNull(),
            "position": NSNull(),
            "fillColor": NSNull(),
            "contentsScale": NSNull(),
            "hidden": NSNull(),
        ]
        // Line and arrow are opaque and fade together; the glow stays outside, with its own opacity.
        let stroke = CALayer()
        stroke.opacity = Float(TrailStyle.opacity)
        stroke.allowsGroupOpacity = appearance.trailEffects.showsArrow
        stroke.actions = ["bounds": NSNull(), "position": NSNull()]
        stroke.addSublayer(layer)
        stroke.addSublayer(arrow)
        panel.contentView?.layer?.addSublayer(glow)
        panel.contentView?.layer?.addSublayer(stroke)
        strokeGroup = stroke
        trailPanel = panel
        glowLayer = glow
        trailLayer = layer
        arrowLayer = arrow
        applyEffectVisibility()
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

        let symbol = NSImageView()
        symbol.imageScaling = .scaleNone
        symbol.contentTintColor = .labelColor
        symbol.setAccessibilityElement(false)
        symbol.isHidden = true
        effect.addSubview(symbol)

        let name = NSTextField(labelWithString: "")
        name.font = .systemFont(ofSize: Self.hudNameFontSize, weight: .semibold)
        name.textColor = .labelColor
        name.lineBreakMode = .byTruncatingTail
        name.setAccessibilityElement(false)
        name.isHidden = true
        effect.addSubview(name)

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
        hudSymbolView = symbol
        hudNameLabel = name
        hudHintLabels = hintLabels
        return panel
    }

    /// Rounded mask for the HUD background, built once. Stretchable through cap insets.
    private static let hudMaskImage: NSImage = OverlayPanel.roundedMaskImage(cornerRadius: hudCornerRadius)
}
