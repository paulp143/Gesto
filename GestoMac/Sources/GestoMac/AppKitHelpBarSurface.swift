import AppKit
import GestoCore

/// AppKit side of the help bar (issue #28): one click-through overlay panel with up to
/// `HelpBarController.maximumEntries` labels. Created on the first show, then only ordered out.
/// Background material follows `material` (issues #38, #39).
@MainActor
final class AppKitHelpBarSurface: HelpBarSurface {
    static let fontSize: CGFloat = 15
    static let paddingX: CGFloat = 16
    static let paddingY: CGFloat = 10
    static let columnSpacing: CGFloat = 24
    static let rowSpacing: CGFloat = 4
    static let cornerRadius: CGFloat = 12

    /// Where the bar appears (issue #177). Set by `AppDelegate` when settings change. "At the pointer" uses
    /// the pointer location at the moment the bar is shown.
    var position: OverlayPosition = .bottomCenter

    private(set) var panel: OverlayPanel?
    private(set) var entryLabels: [NSTextField] = []
    /// Material of the current background, `nil` before the first show. Tests read it.
    private(set) var appliedMaterial: OverlayMaterial?
    /// Holds the labels; moved between backgrounds when the material changes.
    private(set) var contentContainer: NSView?
    private let material: @MainActor () -> OverlayMaterial

    /// `material` is read on every show; the background is only rebuilt when it changed (issue #39).
    init(material: @escaping @MainActor () -> OverlayMaterial = { .visualEffect }) {
        self.material = material
    }

    func show(_ lines: [String]) {
        let screens = NSScreen.screens
        let pointer = NSEvent.mouseLocation
        guard let visible = Self.visibleFrame(
            pointer: pointer,
            screenFrames: screens.map(\.frame),
            visibleFrames: screens.map(\.visibleFrame)
        ) else { return }

        let panel = self.panel ?? makePanel()
        applyMaterial(to: panel)

        let visibleLines = lines.prefix(entryLabels.count)
        for i in entryLabels.indices {
            if i < visibleLines.count {
                entryLabels[i].stringValue = visibleLines[i]
                entryLabels[i].isHidden = false
            } else {
                entryLabels[i].isHidden = true
            }
        }

        // sizeThatFits includes NSTextFieldCell's horizontal padding; intrinsicContentSize omits it
        // and would make the label frame ~4 pt too narrow, causing tail truncation ("…").
        let unconstrained = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let entrySizes = visibleLines.indices.map { entryLabels[$0].sizeThatFits(unconstrained) }
        let layout = HelpBarLayout.make(
            entrySizes: entrySizes,
            paddingX: Self.paddingX,
            paddingY: Self.paddingY,
            columnSpacing: Self.columnSpacing,
            rowSpacing: Self.rowSpacing,
            maximumWidth: visible.width
        )

        for (i, frame) in layout.entryFrames.enumerated() {
            entryLabels[i].frame = frame
        }

        panel.setFrame(
            OverlayGeometry.overlayFrame(
                contentSize: layout.contentSize,
                position: position,
                pointer: pointer,
                in: visible
            ),
            display: true
        )

        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    func hide() {
        panel?.orderOut(nil)
    }

    /// Visible frame of the screen with `pointer` (or the nearest one); `nil` without screens.
    static func visibleFrame(pointer: CGPoint, screenFrames: [CGRect], visibleFrames: [CGRect]) -> CGRect? {
        guard let i = OverlayGeometry.indexOfScreen(containing: pointer, in: screenFrames),
              i < visibleFrames.count else { return nil }
        return visibleFrames[i]
    }

    private func makePanel() -> OverlayPanel {
        let panel = OverlayPanel.make(contentRect: .zero)
        let container = NSView()

        var labels: [NSTextField] = []
        for _ in 0..<HelpBarController.maximumEntries {
            let label = NSTextField(labelWithString: "")
            label.font = .monospacedSystemFont(ofSize: Self.fontSize, weight: .regular)
            label.textColor = .labelColor
            label.lineBreakMode = .byTruncatingTail
            label.setAccessibilityElement(false)
            label.isHidden = true
            container.addSubview(label)
            labels.append(label)
        }

        self.contentContainer = container
        self.panel = panel
        self.entryLabels = labels
        return panel
    }

    /// Swaps the panel background when the material changed since the last show. No-op otherwise.
    private func applyMaterial(to panel: OverlayPanel) {
        let wanted = material()
        guard wanted != appliedMaterial, let container = contentContainer else { return }
        OverlayBackground.detach(container, from: panel.contentView)
        panel.contentView = OverlayBackground.make(
            wanted,
            embedding: container,
            cornerRadius: Self.cornerRadius,
            visualEffectMask: { OverlayPanel.roundedMaskImage(cornerRadius: Self.cornerRadius) }
        )
        appliedMaterial = wanted
    }
}
