import AppKit
import GestoCore
import Testing

@MainActor
@Suite("AppKit gesture feedback surface (issue #177)")
struct AppKitGestureFeedbackSurfaceTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    /// A stroke start on the primary screen, 100 points from its top-left corner.
    private let strokeStart = GesturePoint(x: 100, y: 100, timestamp: 0)

    private func appearance(
        width: Int = TrailStyle.defaultWidth,
        color: TrailColor = .accent,
        hud: OverlayPosition = .bottomCenter
    ) -> FeedbackAppearance {
        var settings = GestoSettings(hudPosition: hud)
        settings.setTrailWidth(width)
        settings.setTrailColor(color)
        return FeedbackAppearance(settings)
    }

    private func components(_ color: CGColor?) -> [Double] {
        (color?.components ?? []).map { Double($0) }
    }

    @Test func beginStrokeAppliesWidthAndColor() {
        guard !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        surface.appearance = appearance(width: 7, color: .rgb(0xFF0000))
        surface.beginStroke(at: strokeStart)
        let layer = surface.trailLayer
        #expect(layer?.lineWidth == 7)
        let parts = components(layer?.strokeColor)
        #expect(parts.count == 4)
        #expect(abs(parts[0] - 1) < 1e-6 && abs(parts[1]) < 1e-6 && abs(parts[2]) < 1e-6)
        #expect(abs(parts[3] - TrailStyle.opacity) < 1e-6)
        surface.hideTrail()
    }

    @Test func accentColorFollowsTheSystemAccent() {
        guard !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        surface.beginStroke(at: strokeStart)
        let expected = NSColor.controlAccentColor.withAlphaComponent(TrailStyle.opacity).cgColor
        #expect(surface.trailLayer?.strokeColor == expected)
        #expect(surface.trailLayer?.lineWidth == CGFloat(TrailStyle.defaultWidth))
        surface.hideTrail()
    }

    @Test func aChangedAppearanceTakesEffectOnTheNextStroke() {
        guard !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        surface.beginStroke(at: strokeStart)
        #expect(surface.trailLayer?.lineWidth == 4)
        surface.hideTrail()
        surface.appearance = appearance(width: 9)
        surface.beginStroke(at: strokeStart)
        #expect(surface.trailLayer?.lineWidth == 9)
        surface.hideTrail()
    }

    @Test func hudFollowsAFixedPosition() {
        guard let screen = NSScreen.screens.first else { return }
        let surface = AppKitGestureFeedbackSurface()
        surface.appearance = appearance(hud: OverlayPreset.topLeft.position)
        surface.beginStroke(at: strokeStart)
        surface.setHUDText("→", hints: [])
        guard let panel = surface.hudPanel else {
            Issue.record("Expected the HUD panel to be created")
            return
        }
        let expected = OverlayGeometry.overlayFrame(
            contentSize: panel.frame.size,
            position: OverlayPreset.topLeft.position,
            pointer: nil,
            in: screen.visibleFrame
        )
        #expect(panel.frame == expected)
        surface.hideHUD()
        surface.hideTrail()
    }

    @Test func hudAtThePointerStaysWhereTheStrokeStarted() {
        guard let screen = NSScreen.screens.first else { return }
        let surface = AppKitGestureFeedbackSurface()
        surface.appearance = appearance(hud: .pointer)
        surface.beginStroke(at: strokeStart)
        surface.setHUDText("→", hints: [])
        guard let panel = surface.hudPanel else {
            Issue.record("Expected the HUD panel to be created")
            return
        }
        // GesturePoint is y-down from the primary screen's top; AppKit is y-up from its bottom.
        let startOnScreen = CGPoint(x: 100, y: screen.frame.height - 100)
        let expected = OverlayGeometry.overlayFrame(
            contentSize: panel.frame.size,
            position: .pointer,
            pointer: startOnScreen,
            in: screen.visibleFrame
        )
        #expect(panel.frame == expected)
        // A later direction changes the text, not the anchor.
        surface.setHUDText("→↓", hints: [])
        #expect(panel.frame.minX == expected.minX)
        surface.hideHUD()
        surface.hideTrail()
    }

    @Test func aHintAfterAStrokeAppearsOnAScreenWithoutTheOldStrokeOrigin() {
        guard !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        surface.beginStroke(at: strokeStart)
        surface.setHUDText("→", hints: [])
        surface.hideHUD()
        surface.hideTrail()
        // No stroke is running now: the hint is placed from the pointer, on a screen that exists.
        surface.setHUDText("App nicht verfügbar", hints: [])
        guard let panel = surface.hudPanel else {
            Issue.record("Expected the HUD panel to exist")
            return
        }
        #expect(NSScreen.screens.contains { $0.visibleFrame.contains(panel.frame) })
        surface.hideHUD()
    }
}
