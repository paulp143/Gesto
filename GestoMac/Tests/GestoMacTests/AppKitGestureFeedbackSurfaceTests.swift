import AppKit
import GestoCore
import Testing

/// The AppKit side of the live feedback: trail panel, HUD panel and their layout (issues #27, #158).
/// The controller above it is tested with fakes; these tests use the real windows.
@MainActor
@Suite("AppKit gesture feedback surface")
struct AppKitGestureFeedbackSurfaceTests {
    init() {
        // The test bundle has no host app; AppKit windows need an application object.
        _ = NSApplication.shared
    }

    /// Far outside every screen; the surface puts such a stroke on the nearest screen.
    private let offScreen = GesturePoint(x: -100_000, y: -100_000, timestamp: 0)

    /// Centre of the primary screen in GesturePoint coordinates (y down), or nil without a screen.
    private func primaryCenter() -> GesturePoint? {
        guard let primary = NSScreen.screens.first else { return nil }
        return GesturePoint(x: primary.frame.midX, y: primary.frame.height / 2, timestamp: 0)
    }

    @Test func createsNothingBeforeTheFirstStroke() {
        let surface = AppKitGestureFeedbackSurface()
        #expect(surface.trailPanel == nil)
        #expect(surface.hudPanel == nil)
        #expect(surface.trailLayer == nil)
        #expect(surface.hudLabel == nil)
        #expect(surface.hudHintLabels.isEmpty)
    }

    @Test func trailAndHUDBeforeAStrokeAreNoOps() {
        let surface = AppKitGestureFeedbackSurface()
        surface.setTrail([offScreen])
        surface.setHUDText("←", hints: ["hint"])
        #expect(surface.trailPanel == nil)
        #expect(surface.hudPanel == nil)
    }

    @Test func hidingWhileIdleIsSafe() {
        let surface = AppKitGestureFeedbackSurface()
        surface.hideTrail()
        surface.hideHUD()
        #expect(surface.trailPanel == nil)
        #expect(surface.hudPanel == nil)
    }

    @Test func aStrokeOutsideEveryScreenUsesTheNearestScreen() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        surface.beginStroke(at: offScreen)
        guard !NSScreen.screens.isEmpty else {
            // Without a screen nothing is shown and the HUD stays a no-op.
            #expect(surface.trailPanel == nil)
            surface.setHUDText("←", hints: [])
            #expect(surface.hudPanel == nil)
            return
        }
        let panel = try #require(surface.trailPanel)
        #expect(NSScreen.screens.map(\.frame).contains(panel.frame))
        #expect(panel.isVisible)
        // The stroke's screen is known now, so the HUD can be shown.
        surface.setHUDText("←", hints: [])
        #expect(try #require(surface.hudPanel).isVisible)
    }

    @Test func aStrokeOnThePrimaryScreenShowsTheTrailPanelOnThatScreen() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer { surface.hideTrail() }
        guard let origin = primaryCenter(), let primary = NSScreen.screens.first else {
            surface.beginStroke(at: offScreen)
            #expect(surface.trailPanel == nil)
            return
        }
        surface.beginStroke(at: origin)
        let panel = try #require(surface.trailPanel)
        #expect(panel.frame == primary.frame)
        #expect(panel.isVisible)
        #expect(try #require(surface.trailLayer).frame.size == primary.frame.size)
    }

    @Test func aSecondStrokeReusesThePanel() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer { surface.hideTrail() }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        let first = try #require(surface.trailPanel)
        surface.hideTrail()
        surface.beginStroke(at: origin)
        #expect(surface.trailPanel === first)
        #expect(first.isVisible)
    }

    @Test func theTrailPathFollowsThePoints() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer { surface.hideTrail() }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        surface.setTrail([origin, GesturePoint(x: origin.x + 100, y: origin.y, timestamp: 0.1)])
        let path = try #require(surface.trailLayer?.path)
        #expect(abs(path.boundingBoxOfPath.width - 100) <= 1)
        #expect(abs(path.boundingBoxOfPath.height) <= 1)
        surface.setTrail([])
        #expect(surface.trailLayer?.path?.isEmpty == true)
    }

    @Test(arguments: [0, 1, 3])
    func hudShowsTheTitleAndOnlyAsManyHintLinesAsGiven(hintCount: Int) throws {
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        surface.setHUDText("↑→", hints: (0..<hintCount).map { "hint \($0)" })
        #expect(surface.hudLabel?.stringValue == "↑→")
        // All hint lines exist once; only the given ones are shown.
        #expect(surface.hudHintLabels.count == GestureFeedbackController.maximumHints)
        #expect(surface.hudHintLabels.filter { !$0.isHidden }.count == hintCount)
        #expect(try #require(surface.hudPanel).isVisible)
    }

    @Test func fewerHintsHideTheLinesOfThePreviousText() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        surface.setHUDText("↑", hints: ["a", "b", "c"])
        surface.setHUDText("↑→", hints: ["a"])
        #expect(surface.hudHintLabels.filter { !$0.isHidden }.count == 1)
        #expect(surface.hudHintLabels.first?.stringValue == "a")
    }

    @Test func anOversizedTitleIsClampedToTheVisibleWidth() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        guard let origin = primaryCenter(), let primary = NSScreen.screens.first else { return }
        surface.beginStroke(at: origin)
        surface.setHUDText(String(repeating: "←", count: 2_000), hints: [])
        let panel = try #require(surface.hudPanel)
        #expect(panel.frame.width <= primary.visibleFrame.width + 1)
    }

    @Test func hideTrailClearsThePathAndHidesThePanel() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer { surface.hideTrail() }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        surface.setTrail([origin, GesturePoint(x: origin.x + 50, y: origin.y, timestamp: 0.1)])
        let panel = try #require(surface.trailPanel)
        surface.hideTrail()
        #expect(surface.trailLayer?.path == nil)
        #expect(!panel.isVisible)
    }

    @Test func hideHUDHidesThePanel() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        surface.setHUDText("←", hints: [])
        let panel = try #require(surface.hudPanel)
        #expect(panel.isVisible)
        surface.hideHUD()
        #expect(!panel.isVisible)
    }
}
