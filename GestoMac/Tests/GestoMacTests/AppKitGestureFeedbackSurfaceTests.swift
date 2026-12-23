import AppKit
import GestoCore
import Testing

/// The AppKit side of the live feedback: trail panel, HUD panel, their layout (issues #27, #158) and the
/// configurable appearance and HUD position (issue #177).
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

    /// Most tests below return early without a screen, which would pass without checking anything.
    /// CI runners have a screen, so a missing one there is a failure and not a silent pass.
    @Test func aScreenIsAvailableOnCI() {
        guard ProcessInfo.processInfo.environment["CI"] != nil else { return }
        #expect(!NSScreen.screens.isEmpty)
    }

    @Test func createsNothingBeforeTheFirstStroke() {
        let surface = AppKitGestureFeedbackSurface()
        #expect(surface.trailPanel == nil)
        #expect(surface.hudPanel == nil)
        #expect(surface.trailLayer == nil)
        #expect(surface.hudLabel == nil)
        #expect(surface.hudSymbolView == nil)
        #expect(surface.hudNameLabel == nil)
        #expect(surface.hudHintLabels.isEmpty)
    }

    @Test func trailAndHUDBeforeAStrokeAreNoOps() {
        let surface = AppKitGestureFeedbackSurface()
        surface.setTrail([offScreen])
        surface.setHUDText("←", hints: ["hint"])
        surface.setHUDGesture(Gesture(.left), name: nil, hints: [])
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

    /// An off-centre, horizontal stroke: the y-flip (screen y down to AppKit y up) and the shift into
    /// the panel's coordinates only show when the stroke is not on the vertical middle of the screen.
    @Test func theTrailPathIsFlippedAndShiftedIntoThePanel() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer { surface.hideTrail() }
        guard let primary = NSScreen.screens.first else { return }
        let start = GesturePoint(x: primary.frame.minX + 200, y: 100, timestamp: 0)
        surface.beginStroke(at: start)
        surface.setTrail([start, GesturePoint(x: start.x + 50, y: start.y, timestamp: 0.1)])
        let panel = try #require(surface.trailPanel)
        let box = try #require(surface.trailLayer?.path).boundingBoxOfPath
        #expect(abs(box.minX - (start.x - panel.frame.minX)) <= 1)
        #expect(abs(box.minY - (primary.frame.height - 100 - panel.frame.minY)) <= 1)
    }

    @Test func theTrailPathFollowsThePoints() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer { surface.hideTrail() }
        guard let origin = primaryCenter() else { return }
        // The arrow lies on the line and never changes it; off here so only the line is measured.
        surface.appearance = effects(arrow: false)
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

    @Test func twoDirectionsShowTheSymbolAndTheName() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        surface.setHUDGesture(Gesture(.up, .left), name: "Undo", hints: [])
        let symbol = try #require(surface.hudSymbolView)
        let name = try #require(surface.hudNameLabel)
        #expect(!symbol.isHidden)
        #expect(surface.hudLabel?.isHidden == true)
        #expect(name.stringValue == "Undo")
        #expect(name.frame.minX > symbol.frame.maxX)
    }

    @Test func threeDirectionsShowTheArrowText() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        surface.setHUDGesture(Gesture(.up, .left, .down), name: nil, hints: [])
        #expect(surface.hudLabel?.stringValue == "↑←↓")
        #expect(surface.hudLabel?.isHidden == false)
        #expect(surface.hudSymbolView?.isHidden == true)
        #expect(surface.hudNameLabel?.isHidden == true)
    }

    @Test func plainTextHidesSymbolAndName() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        surface.setHUDGesture(Gesture(.right), name: "Forward", hints: [])
        surface.setHUDText("x", hints: [])
        #expect(surface.hudSymbolView?.isHidden == true)
        #expect(surface.hudNameLabel?.isHidden == true)
        #expect(surface.hudLabel?.isHidden == false)
        #expect(surface.hudLabel?.stringValue == "x")
    }

    @Test func hintsStayBelowTheRow() throws {
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        guard let origin = primaryCenter() else { return }
        surface.beginStroke(at: origin)
        surface.setHUDGesture(Gesture(.right), name: "Forward", hints: ["a", "b"])
        let symbol = try #require(surface.hudSymbolView)
        let hints = surface.hudHintLabels.filter { !$0.isHidden }
        #expect(hints.count == 2)
        for hint in hints {
            #expect(hint.frame.maxY <= symbol.frame.minY)
        }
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

    // MARK: - Appearance and HUD position (issue #177)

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
        #expect(abs(parts[3] - 1) < 1e-6)
        #expect(abs(Double(surface.strokeGroup?.opacity ?? 0) - TrailStyle.opacity) < 1e-6)
        surface.hideTrail()
    }

    @Test func accentColorFollowsTheSystemAccent() {
        guard !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        surface.beginStroke(at: strokeStart)
        let expected = NSColor.controlAccentColor.withAlphaComponent(1).cgColor
        #expect(surface.trailLayer?.strokeColor == expected)
        #expect(surface.arrowLayer?.fillColor == expected)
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

    // MARK: - Glow and arrow (issues #303, #304)

    /// A trail of points 3 pt apart from `center` to the right, `length` points long.
    private func rightwardTrail(from center: GesturePoint, length: Double) -> [GesturePoint] {
        stride(from: 0.0, through: length, by: 3).map { offset in
            GesturePoint(x: center.x + offset, y: center.y, timestamp: offset)
        }
    }

    private func effects(glow: Bool = true, arrow: Bool = true, scale: Int = 100) -> FeedbackAppearance {
        var settings = GestoSettings()
        settings.trailEffects = TrailEffects(showsGlow: glow, showsArrow: arrow, arrowScalePercent: scale)
        return FeedbackAppearance(settings)
    }

    @Test func glowAndArrowFollowTheTrail() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        // Glow is off by default (issue #304), so it is turned on explicitly here.
        surface.appearance = effects()
        surface.beginStroke(at: center)
        surface.setTrail(rightwardTrail(from: center, length: 40))
        #expect(surface.glowLayer?.isHidden == false)
        #expect(surface.glowLayer?.shadowPath != nil)
        #expect(surface.arrowLayer?.path != nil)
        #expect(surface.glowLayer?.shadowRadius == 8)
        #expect(surface.glowLayer?.shadowOpacity == 0.8)
        #expect(surface.glowLayer?.isHidden == false)
        #expect(surface.glowLayer?.path == nil)
    }

    @Test func layerOrderIsGlowLineArrow() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        surface.beginStroke(at: center)
        let sublayers = try #require(surface.trailPanel?.contentView?.layer?.sublayers)
        #expect(sublayers.count == 2)
        #expect(sublayers[0] === surface.glowLayer)
        #expect(sublayers[1] === surface.strokeGroup)
        let stroke = try #require(surface.strokeGroup?.sublayers)
        #expect(stroke.count == 2)
        #expect(stroke[0] === surface.trailLayer)
        #expect(stroke[1] === surface.arrowLayer)
    }

    @Test func glowOffHidesItImmediately() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        surface.beginStroke(at: center)
        surface.setTrail(rightwardTrail(from: center, length: 40))
        surface.appearance = effects(glow: false)
        #expect(surface.glowLayer?.isHidden == true)
        #expect(surface.glowLayer?.shadowPath == nil)
        surface.setTrail(rightwardTrail(from: center, length: 60))
        #expect(surface.glowLayer?.shadowPath == nil)
    }

    @Test func arrowOffDrawsTheFullLine() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        surface.appearance = effects(arrow: false)
        surface.beginStroke(at: center)
        let trail = rightwardTrail(from: center, length: 40)
        surface.setTrail(trail)
        #expect(surface.arrowLayer?.path == nil)
        let panel = try #require(surface.trailPanel)
        let height = try #require(NSScreen.screens.first).frame.height
        let last = OverlayGeometry.localPoint(trail[trail.count - 1], primaryScreenHeight: height, in: panel.frame)
        let end = try #require(surface.trailLayer?.path?.currentPoint)
        #expect(abs(end.x - last.x) < 0.01 && abs(end.y - last.y) < 0.01)
    }

    @Test func theLineIsTheSameWithAndWithoutTheArrow() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        // A sharp corner at the end: the arrow lies across the line.
        var trail = rightwardTrail(from: center, length: 40)
        let end = trail[trail.count - 1]
        trail.append(GesturePoint(x: end.x, y: end.y + 5, timestamp: 50))
        trail.append(GesturePoint(x: end.x, y: end.y + 10, timestamp: 51))
        surface.appearance = effects(arrow: false)
        surface.beginStroke(at: center)
        surface.setTrail(trail)
        let plain = try #require(surface.trailLayer?.path)
        surface.appearance = effects(arrow: true)
        surface.setTrail(trail)
        #expect(surface.arrowLayer?.path != nil)
        #expect(surface.trailLayer?.path == plain)
    }

    @Test func lineAndArrowFadeAsOneOnlyWhileTheArrowIsOn() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        surface.beginStroke(at: center)
        let group = try #require(surface.strokeGroup)
        #expect(group.allowsGroupOpacity)
        surface.appearance = effects(arrow: false)
        #expect(!group.allowsGroupOpacity)
        surface.appearance = effects(arrow: true)
        #expect(group.allowsGroupOpacity)
    }

    @Test func aNewStrokeDoesNotInheritTheArrowDirection() {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        surface.beginStroke(at: center)
        surface.setTrail(rightwardTrail(from: center, length: 40))
        // Too short for a direction of its own: the arrow keeps the one of this stroke.
        surface.setTrail(rightwardTrail(from: center, length: 3))
        #expect(surface.arrowLayer?.path != nil)
        surface.beginStroke(at: center)
        surface.setTrail(rightwardTrail(from: center, length: 3))
        #expect(surface.arrowLayer?.path == nil)
    }

    @Test func theGlowHasNoHoleWhereArrowAndLineOverlap() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        surface.appearance = effects()
        for direction in [1.0, -1] {
            surface.beginStroke(at: center)
            let trail = rightwardTrail(from: center, length: 40).map {
                GesturePoint(x: center.x + ($0.x - center.x) * direction, y: $0.y, timestamp: $0.timestamp)
            }
            surface.setTrail(trail)
            let under = try #require(surface.trailLayer?.path?.currentPoint)
            #expect(try #require(surface.glowLayer?.shadowPath).contains(under, using: .winding))
        }
    }

    @Test func shortTrailShowsNoArrow() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        surface.beginStroke(at: center)
        surface.setTrail(rightwardTrail(from: center, length: 9))
        #expect(surface.arrowLayer?.path == nil)
    }

    @Test func hideTrailClearsAllPaths() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        surface.beginStroke(at: center)
        surface.setTrail(rightwardTrail(from: center, length: 40))
        surface.hideTrail()
        surface.hideHUD()
        #expect(surface.trailLayer?.path == nil)
        #expect(surface.arrowLayer?.path == nil)
        #expect(surface.glowLayer?.shadowPath == nil)
    }

    @Test func glowColourFollowsTheLineColour() throws {
        guard let center = primaryCenter(), !NSScreen.screens.isEmpty else { return }
        let surface = AppKitGestureFeedbackSurface()
        defer {
            surface.hideTrail()
            surface.hideHUD()
        }
        var settings = GestoSettings()
        settings.setTrailColor(.rgb(0xFF0000))
        surface.appearance = FeedbackAppearance(settings)
        surface.beginStroke(at: center)
        let parts = (surface.glowLayer?.shadowColor?.components ?? []).map { Double($0) }
        #expect(parts.count == 4)
        #expect(abs(parts[0] - 1) < 1e-6 && abs(parts[1]) < 1e-6 && abs(parts[2]) < 1e-6)
        #expect(abs(parts[3] - 1) < 1e-6)
    }
}
