import AppKit
import GestoCore
import Testing

@MainActor
@Suite("Overlay panels")
struct OverlayPanelTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    @Test func panelIsClickThroughNonActivatingAndVisibleOverFullScreen() {
        let panel = OverlayPanel.make(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.isOpaque)
        #expect(panel.backgroundColor == .clear)
        #expect(!panel.hidesOnDeactivate)
        #expect(panel.level == .screenSaver)
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(panel.styleMask.contains(.nonactivatingPanel))
    }

    @Test func panelNeverTakesKeyOrMain() {
        let panel = OverlayPanel.make(contentRect: .zero)
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        #expect(!panel.isReleasedWhenClosed)
        #expect(panel.animationBehavior == .none)
    }

    @Test func surfaceCreatesNothingBeforeFirstStroke() {
        let surface = AppKitGestureFeedbackSurface()
        #expect(surface.trailPanel == nil)
        #expect(surface.hudPanel == nil)
    }

    @Test func hidingAndDrawingIdleSurfaceIsSafe() {
        let surface = AppKitGestureFeedbackSurface()
        surface.hideTrail()
        surface.hideHUD()
        surface.setTrail([GesturePoint(x: 0, y: 0, timestamp: 0)])
        surface.setHUDText("→", hints: ["→↓ Test"])
        #expect(surface.trailPanel == nil)
        #expect(surface.hudPanel == nil)
    }

    @Test func roundedMaskStretchesWithCapInsets() {
        let image = OverlayPanel.roundedMaskImage(cornerRadius: 12)
        #expect(image.capInsets.top == 12)
        #expect(image.capInsets.left == 12)
        #expect(image.capInsets.bottom == 12)
        #expect(image.capInsets.right == 12)
        #expect(image.resizingMode == .stretch)
    }
}
