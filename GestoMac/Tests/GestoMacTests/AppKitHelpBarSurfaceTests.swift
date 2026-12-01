import AppKit
import GestoCore
import Testing

@MainActor
@Suite("AppKit help bar surface")
struct AppKitHelpBarSurfaceTests {
    init() {
        _ = NSApplication.shared
    }

    @Test("surface creates nothing before the first show")
    func surfaceCreatesNothingBeforeTheFirstShow() {
        let surface = AppKitHelpBarSurface()
        #expect(surface.panel == nil)
        #expect(surface.entryLabels.isEmpty)
    }

    @Test("hiding an idle surface is safe")
    func hidingAnIdleSurfaceIsSafe() {
        let surface = AppKitHelpBarSurface()
        surface.hide()
        #expect(surface.panel == nil)
    }

    @Test("visible frame is that of the screen with the pointer")
    func visibleFrameIsThatOfTheScreenWithThePointer() {
        let screenFrames = [
            CGRect(x: 0, y: 0, width: 1440, height: 900),
            CGRect(x: 1440, y: 0, width: 1920, height: 1080),
        ]
        let visibleFrames = [
            CGRect(x: 0, y: 25, width: 1440, height: 875),
            CGRect(x: 1440, y: 0, width: 1920, height: 1050),
        ]
        let frame = AppKitHelpBarSurface.visibleFrame(
            pointer: CGPoint(x: 1500, y: 500),
            screenFrames: screenFrames,
            visibleFrames: visibleFrames
        )
        #expect(frame == visibleFrames[1])
    }

    @Test("visible frame falls back to the nearest screen")
    func visibleFrameFallsBackToTheNearestScreen() {
        let screenFrames = [
            CGRect(x: 0, y: 0, width: 1440, height: 900),
        ]
        let visibleFrames = [
            CGRect(x: 0, y: 25, width: 1440, height: 875),
        ]
        let frame = AppKitHelpBarSurface.visibleFrame(
            pointer: CGPoint(x: -100, y: -100),
            screenFrames: screenFrames,
            visibleFrames: visibleFrames
        )
        #expect(frame == visibleFrames[0])
    }

    @Test("visible frame is nil without screens")
    func visibleFrameIsNilWithoutScreens() {
        let frame = AppKitHelpBarSurface.visibleFrame(
            pointer: CGPoint(x: 100, y: 100),
            screenFrames: [],
            visibleFrames: []
        )
        #expect(frame == nil)
    }

    @Test("show creates a non-activating click-through panel with twelve labels")
    func showCreatesANonActivatingClickThroughPanelWithTwelveLabels() {
        let surface = AppKitHelpBarSurface()
        surface.show(["a", "b"])
        if NSScreen.screens.isEmpty {
            #expect(surface.panel == nil)
        } else {
            guard let panel = surface.panel else {
                Issue.record("Expected panel to be created")
                return
            }
            #expect(panel.ignoresMouseEvents)
            #expect(!panel.canBecomeKey)
            #expect(panel.styleMask.contains(.nonactivatingPanel))
            #expect(surface.entryLabels.count == 12)
            #expect(!surface.entryLabels[0].isHidden)
            #expect(!surface.entryLabels[1].isHidden)
            for label in surface.entryLabels.dropFirst(2) {
                #expect(label.isHidden)
            }
        }
        surface.hide()
    }

    @Test("show sizes labels to fit their cell padding without truncation")
    func showSizesLabelsToFitWithoutTruncation() {
        guard !NSScreen.screens.isEmpty else { return }
        let surface = AppKitHelpBarSurface()
        surface.show(["↓↑ Lautstärke erhöhen", "↑← Rückgängig"])
        let unconstrained = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let neededWidth = surface.entryLabels[0].sizeThatFits(unconstrained).width
        #expect(surface.entryLabels[0].frame.width >= neededWidth)
        surface.hide()
    }

    @Test("show ignores lines beyond the twelve label slots")
    func showIgnoresLinesBeyondMaximumEntries() {
        let surface = AppKitHelpBarSurface()
        surface.show(Array(repeating: "↑ Test", count: 15))
        if !NSScreen.screens.isEmpty {
            #expect(surface.entryLabels.count == 12)
            #expect(surface.entryLabels.allSatisfy { !$0.isHidden })
        }
        surface.hide()
    }

    @Test("the panel follows a fixed position (issue #177)")
    func panelFollowsAFixedPosition() {
        guard !NSScreen.screens.isEmpty else { return }
        for preset in [OverlayPreset.topLeft, .center, .bottomRight, .bottomCenter] {
            let surface = AppKitHelpBarSurface()
            surface.position = preset.position
            surface.show(["a", "b"])
            let screens = NSScreen.screens
            guard let panel = surface.panel,
                  let visible = AppKitHelpBarSurface.visibleFrame(
                    pointer: NSEvent.mouseLocation,
                    screenFrames: screens.map(\.frame),
                    visibleFrames: screens.map(\.visibleFrame)
                  ) else {
                Issue.record("Expected a panel and a visible frame for \(preset)")
                return
            }
            let expected = OverlayGeometry.overlayFrame(
                contentSize: panel.frame.size,
                position: preset.position,
                pointer: nil,
                in: visible
            )
            #expect(panel.frame == expected, "\(preset)")
            surface.hide()
        }
    }

    @Test("at the pointer the panel stays inside the visible frame (issue #177)")
    func pointerPositionStaysInsideTheVisibleFrame() {
        guard !NSScreen.screens.isEmpty else { return }
        let surface = AppKitHelpBarSurface()
        surface.position = .pointer
        surface.show(["a", "b"])
        if let panel = surface.panel {
            #expect(NSScreen.screens.contains { $0.visibleFrame.contains(panel.frame) })
        } else {
            Issue.record("Expected the panel to be created")
        }
        surface.hide()
    }

    @Test("the default position is bottom center")
    func defaultPositionIsBottomCenter() {
        #expect(AppKitHelpBarSurface().position == .bottomCenter)
    }

    @Test("applied material is nil before the first show")
    func appliedMaterialIsNilBeforeTheFirstShow() {
        #expect(AppKitHelpBarSurface().appliedMaterial == nil)
    }

    @Test("default init uses the visual effect background")
    func defaultInitUsesTheVisualEffectBackground() {
        guard !NSScreen.screens.isEmpty else { return }
        let surface = AppKitHelpBarSurface()
        surface.show(["a"])
        #expect(surface.appliedMaterial == .visualEffect)
        #expect(surface.panel?.contentView is NSVisualEffectView)
        #expect(surface.entryLabels[0].superview === surface.contentContainer)
        surface.hide()
    }

    @Test("liquid glass material uses the glass view")
    func liquidGlassMaterialUsesTheGlassView() {
        guard !NSScreen.screens.isEmpty else { return }
        let box = HelpBarMaterialBox(.liquidGlass)
        let surface = AppKitHelpBarSurface(material: { box.value })
        surface.show(["a"])
        if #available(macOS 26, *) {
            let glass = surface.panel?.contentView as? NSGlassEffectView
            #expect(glass != nil)
            #expect(glass?.cornerRadius == AppKitHelpBarSurface.cornerRadius)
            #expect(glass?.contentView === surface.contentContainer)
        } else {
            #expect(surface.panel?.contentView is NSVisualEffectView)
        }
        #expect(surface.appliedMaterial == .liquidGlass)
        surface.hide()
    }

    @Test("changing the material swaps only the background")
    func changingTheMaterialSwapsOnlyTheBackground() {
        guard !NSScreen.screens.isEmpty else { return }
        let box = HelpBarMaterialBox(.visualEffect)
        let surface = AppKitHelpBarSurface(material: { box.value })
        surface.show(["a", "b"])
        let panel = surface.panel
        let labels = surface.entryLabels
        let frames = labels.prefix(2).map(\.frame)
        let background = panel?.contentView

        box.value = .liquidGlass
        surface.show(["a", "b"])

        #expect(surface.panel === panel)
        #expect(surface.appliedMaterial == .liquidGlass)
        if #available(macOS 26, *) {
            let glass = surface.panel?.contentView as? NSGlassEffectView
            #expect(glass != nil)
            #expect(glass?.contentView === surface.contentContainer)
        } else {
            #expect(surface.panel?.contentView is NSVisualEffectView)
            #expect(surface.contentContainer?.superview === surface.panel?.contentView)
        }
        #expect(zip(surface.entryLabels, labels).allSatisfy { $0 === $1 })
        #expect(surface.entryLabels[0].superview === surface.contentContainer)
        #expect(surface.entryLabels.prefix(2).map(\.frame) == frames)
        #expect(surface.panel?.contentView !== background)
        surface.hide()
    }

    @Test("changing back from liquid glass to visual effect reuses content")
    func changingBackToVisualEffectReusesContent() {
        guard !NSScreen.screens.isEmpty else { return }
        let box = HelpBarMaterialBox(.liquidGlass)
        let surface = AppKitHelpBarSurface(material: { box.value })
        surface.show(["a", "b"])
        let panel = surface.panel
        let labels = surface.entryLabels
        let background = panel?.contentView

        surface.hide()
        box.value = .visualEffect
        surface.show(["a", "b"])

        #expect(surface.panel === panel)
        #expect(surface.appliedMaterial == .visualEffect)
        #expect(surface.panel?.contentView is NSVisualEffectView)
        #expect(surface.panel?.contentView !== background)
        #expect(surface.contentContainer?.superview === surface.panel?.contentView)
        #expect(zip(surface.entryLabels, labels).allSatisfy { $0 === $1 })
        #expect(surface.entryLabels[0].superview === surface.contentContainer)
        surface.hide()
    }

    @Test("unchanged material keeps the background", arguments: [OverlayMaterial.visualEffect, .liquidGlass])
    func unchangedMaterialKeepsTheBackground(material: OverlayMaterial) {
        guard !NSScreen.screens.isEmpty else { return }
        let box = HelpBarMaterialBox(material)
        let surface = AppKitHelpBarSurface(material: { box.value })
        surface.show(["a"])
        let background = surface.panel?.contentView
        surface.show(["a"])
        #expect(surface.panel?.contentView === background)
        surface.hide()
    }
}

@MainActor
private final class HelpBarMaterialBox {
    var value: OverlayMaterial
    init(_ value: OverlayMaterial) { self.value = value }
}
