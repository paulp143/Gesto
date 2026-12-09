import AppKit
import GestoCore

/// AppKit implementation of `SearchMenuPanelSurface` (issue #229): a click-through, non-activating
/// rounded panel with one text row per entry. The panel and its views are created on the first
/// `show` and reused. Labels are reassigned only when the titles change; the highlight view moves
/// only when the highlighted row changes. No animations, no timers. The background follows
/// `material`, as in the app menu (issues #38, #39).
@MainActor
final class AppKitSearchMenuPanelSurface: SearchMenuPanelSurface {
    private(set) var panel: OverlayPanel?
    /// Text labels in row order. Created once, `SearchMenuEntry.maximumCount` of them.
    private(set) var labels: [NSTextField] = []
    /// How often the label texts were reassigned. Tests use it to check that an unchanged menu is not redrawn.
    private(set) var labelUpdateCount = 0
    private(set) var highlightView: NSView?
    /// Titles shown by the last show, in row order.
    private(set) var shownTitles: [String] = []
    /// Rows of the current block.
    private(set) var rowCount = 0
    private var highlightedRow: Int?
    /// Holds the labels and the highlight; placed inside the background view.
    private(set) var contentContainer: NSView?
    /// Material of the current background, `nil` before the first show. Tests read it.
    private(set) var appliedMaterial: OverlayMaterial?
    private let material: @MainActor () -> OverlayMaterial

    /// `material` is read on every show; the background is rebuilt only when it changed.
    init(material: @escaping @MainActor () -> OverlayMaterial = { .visualEffect }) {
        self.material = material
    }

    func show(titles: [String], at origin: GesturePoint) {
        let shown = Array(titles.prefix(SearchMenuEntry.maximumCount))
        let panel = panel ?? makePanel()
        rowCount = shown.count
        applyMaterial(to: panel)
        let frame = Self.frame(for: origin, rowCount: rowCount, primaryHeight: Self.primaryScreenHeight)
        panel.setFrame(frame, display: false)
        contentContainer?.frame = CGRect(origin: .zero, size: frame.size)
        panel.contentView?.frame = CGRect(origin: .zero, size: frame.size)
        if shown != shownTitles {
            updateLabels(shown)
            shownTitles = shown
        }
        placeLabels()
        highlightedRow = nil
        highlightView?.isHidden = true
        panel.orderFrontRegardless()
    }

    /// Moves the highlight to `row`. Only the row that changes is touched.
    func setHighlight(_ row: Int?) {
        guard row != highlightedRow else { return }
        highlightedRow = row
        guard let row, row < rowCount, let highlightView else {
            highlightView?.isHidden = true
            return
        }
        highlightView.frame = SearchMenuPanelLayout.rowFrame(row, rowCount: rowCount)
        highlightView.isHidden = false
    }

    func hide() {
        setHighlight(nil)
        panel?.orderOut(nil)
    }

    /// Top-left corner (GesturePoint, y down) of a block with `rowCount` rows opened at `anchor`, moved
    /// into the visible frame of the anchor's screen. Returns `anchor` without screens (headless tests).
    static func origin(for anchor: GesturePoint, rowCount: Int) -> GesturePoint {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return anchor }
        return OverlayGeometry.searchMenuOrigin(
            for: anchor,
            size: SearchMenuPanelLayout.panelSize(rowCount: rowCount),
            primaryScreenHeight: primaryScreenHeight,
            screenFrames: screens.map(\.frame),
            visibleFrames: screens.map(\.visibleFrame)
        )
    }

    /// AppKit frame (y up) of a block with `rowCount` rows whose top-left corner is `origin` (y down).
    static func frame(for origin: GesturePoint, rowCount: Int, primaryHeight: CGFloat) -> CGRect {
        let size = SearchMenuPanelLayout.panelSize(rowCount: rowCount)
        return CGRect(
            x: CGFloat(origin.x),
            y: primaryHeight - CGFloat(origin.y) - size.height,
            width: size.width,
            height: size.height
        )
    }

    private static var primaryScreenHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    /// Label texts follow the titles. Positions follow the row count and are set on every show.
    private func updateLabels(_ titles: [String]) {
        labelUpdateCount += 1
        for (index, label) in labels.enumerated() {
            if index < titles.count {
                label.stringValue = titles[index]
                label.isHidden = false
            } else {
                label.stringValue = ""
                label.isHidden = true
            }
        }
    }

    private func placeLabels() {
        for (index, label) in labels.enumerated() where index < rowCount {
            // Inset so the text does not touch the highlight edge.
            label.frame = SearchMenuPanelLayout.rowFrame(index, rowCount: rowCount).insetBy(dx: 6, dy: 0)
        }
    }

    private func makePanel() -> OverlayPanel {
        let size = SearchMenuPanelLayout.panelSize(rowCount: SearchMenuEntry.maximumCount)
        let panel = OverlayPanel.make(contentRect: CGRect(origin: .zero, size: size))
        let container = NSView(frame: CGRect(origin: .zero, size: size))

        let highlight = NSView(frame: .zero)
        highlight.wantsLayer = true
        highlight.layer?.cornerRadius = 6
        highlight.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.25).cgColor
        highlight.isHidden = true
        container.addSubview(highlight)
        highlightView = highlight

        for _ in 0..<SearchMenuEntry.maximumCount {
            let label = NSTextField(labelWithString: "")
            label.font = .systemFont(ofSize: 13)
            label.lineBreakMode = .byTruncatingTail
            label.isHidden = true
            label.setAccessibilityElement(false)
            container.addSubview(label)
            labels.append(label)
        }

        contentContainer = container
        self.panel = panel
        return panel
    }

    /// Swaps the panel background when the material changed since the last show. No-op otherwise.
    private func applyMaterial(to panel: OverlayPanel) {
        let wanted = material()
        guard wanted != appliedMaterial, let container = contentContainer else { return }
        OverlayBackground.detach(container, from: panel.contentView)
        let radius = SearchMenuPanelLayout.cornerRadius
        panel.contentView = OverlayBackground.make(
            wanted,
            embedding: container,
            cornerRadius: radius,
            visualEffectMask: { OverlayPanel.roundedMaskImage(cornerRadius: radius) }
        )
        appliedMaterial = wanted
    }
}
