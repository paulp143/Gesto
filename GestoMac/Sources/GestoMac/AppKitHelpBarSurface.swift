import AppKit

/// AppKit side of the help bar (issue #28): one click-through overlay panel with up to
/// `HelpBarController.maximumEntries` labels. Created on the first show, then only ordered out.
@MainActor
final class AppKitHelpBarSurface: HelpBarSurface {
    static let fontSize: CGFloat = 15
    static let paddingX: CGFloat = 16
    static let paddingY: CGFloat = 10
    static let columnSpacing: CGFloat = 24
    static let rowSpacing: CGFloat = 4
    static let bottomMargin: CGFloat = 24
    static let cornerRadius: CGFloat = 12

    private(set) var panel: OverlayPanel?
    private(set) var entryLabels: [NSTextField] = []

    func show(_ lines: [String]) {
        let screens = NSScreen.screens
        guard let visible = Self.visibleFrame(
            pointer: NSEvent.mouseLocation,
            screenFrames: screens.map(\.frame),
            visibleFrames: screens.map(\.visibleFrame)
        ) else { return }

        let panel = self.panel ?? makePanel()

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
            OverlayGeometry.hudFrame(
                contentSize: layout.contentSize,
                in: visible,
                bottomMargin: Self.bottomMargin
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
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = OverlayPanel.roundedMaskImage(cornerRadius: Self.cornerRadius)
        effect.autoresizingMask = [.width, .height]

        var labels: [NSTextField] = []
        for _ in 0..<HelpBarController.maximumEntries {
            let label = NSTextField(labelWithString: "")
            label.font = .monospacedSystemFont(ofSize: Self.fontSize, weight: .regular)
            label.textColor = .labelColor
            label.lineBreakMode = .byTruncatingTail
            label.setAccessibilityElement(false)
            label.isHidden = true
            effect.addSubview(label)
            labels.append(label)
        }

        panel.contentView = effect
        self.panel = panel
        self.entryLabels = labels
        return panel
    }
}
