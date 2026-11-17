import AppKit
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
}
