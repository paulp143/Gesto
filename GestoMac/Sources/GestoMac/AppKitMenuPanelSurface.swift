import AppKit
import GestoCore

/// AppKit implementation of `MenuPanelSurface`: a click-through, non-activating panel with a 3×3
/// grid (eight direction cells and the title in the middle). The panel and its views are created
/// on the first `show` and reused, so an idle Gesto has no menu window. No animations, no timers.
@MainActor
final class AppKitMenuPanelSurface: MenuPanelSurface {
    private(set) var panel: OverlayPanel?
    /// Cell views in slot order, and the label inside each.
    private var cells: [NSView] = []
    private var labels: [NSTextField] = []
    private var centerLabel: NSTextField?
    private var highlightedIndex: Int?

    private static let cornerRadius: CGFloat = 14
    private static let cellCornerRadius: CGFloat = 8
    private static let labelInset: CGFloat = 8

    func show(_ content: MenuPanelContent, at anchor: GesturePoint) {
        let panel = panel ?? makePanel()
        panel.setFrame(frame(centeredOn: anchor), display: false)
        for (index, cell) in content.cells.enumerated() where index < labels.count {
            labels[index].stringValue = cell.text
        }
        centerLabel?.stringValue = content.centerTitle
        clearHighlight()
        panel.orderFrontRegardless()
    }

    func setHighlight(_ direction: MenuDirection?) {
        let newIndex = direction?.slotIndex
        guard newIndex != highlightedIndex else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let old = highlightedIndex, cells.indices.contains(old) {
            cells[old].layer?.backgroundColor = nil
        }
        if let new = newIndex, cells.indices.contains(new) {
            cells[new].layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.35).cgColor
        }
        CATransaction.commit()
        highlightedIndex = newIndex
    }

    func hide() {
        clearHighlight()
        panel?.orderOut(nil)
    }

    private func clearHighlight() {
        setHighlight(nil)
    }

    /// Panel frame centered on `anchor`, kept inside the visible area of the anchor's screen.
    /// Without any screen (headless tests) the frame is not clamped.
    private func frame(centeredOn anchor: GesturePoint) -> CGRect {
        let screens = NSScreen.screens
        let size = MenuPanelLayout.panelSize
        guard let primary = screens.first else {
            let point = OverlayGeometry.appKitPoint(anchor, primaryScreenHeight: 0)
            return OverlayGeometry.menuFrame(
                size: size,
                centeredAt: point,
                in: CGRect(x: -1_000_000, y: -1_000_000, width: 2_000_000, height: 2_000_000)
            )
        }
        let point = OverlayGeometry.appKitPoint(anchor, primaryScreenHeight: primary.frame.height)
        let index = OverlayGeometry.indexOfScreen(containing: point, in: screens.map(\.frame)) ?? 0
        return OverlayGeometry.menuFrame(size: size, centeredAt: point, in: screens[index].visibleFrame)
    }

    private func makePanel() -> OverlayPanel {
        let panel = OverlayPanel.make(contentRect: CGRect(origin: .zero, size: MenuPanelLayout.panelSize))
        let effect = NSVisualEffectView(frame: CGRect(origin: .zero, size: MenuPanelLayout.panelSize))
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = Self.maskImage
        effect.autoresizingMask = [.width, .height]

        for direction in MenuDirection.allCases {
            let (cell, label) = makeCell(frame: MenuPanelLayout.cellFrame(for: direction), weight: .regular, alignment: .left)
            effect.addSubview(cell)
            cells.append(cell)
            labels.append(label)
        }
        let (center, label) = makeCell(frame: MenuPanelLayout.centerFrame, weight: .semibold, alignment: .center)
        label.textColor = .secondaryLabelColor
        effect.addSubview(center)
        centerLabel = label

        panel.contentView = effect
        self.panel = panel
        return panel
    }

    /// A layer-backed cell with one single-line label, vertically centered. Frames are set once.
    private func makeCell(
        frame: CGRect,
        weight: NSFont.Weight,
        alignment: NSTextAlignment
    ) -> (NSView, NSTextField) {
        let cell = NSView(frame: frame)
        cell.wantsLayer = true
        cell.layer?.cornerRadius = Self.cellCornerRadius
        cell.layer?.actions = ["backgroundColor": NSNull()]

        let label = NSTextField(labelWithString: "Mg")
        label.font = .systemFont(ofSize: 14, weight: weight)
        label.textColor = .labelColor
        label.alignment = alignment
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        label.setAccessibilityElement(false)
        let height = label.intrinsicContentSize.height
        label.frame = CGRect(
            x: Self.labelInset,
            y: (frame.height - height) / 2,
            width: frame.width - 2 * Self.labelInset,
            height: height
        )
        label.stringValue = ""
        cell.addSubview(label)
        return (cell, label)
    }

    /// Rounded mask for the panel background, built once. Stretchable through cap insets.
    private static let maskImage: NSImage = {
        let radius = cornerRadius
        let size = NSSize(width: radius * 2 + 1, height: radius * 2 + 1)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }()
}
