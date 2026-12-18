import CoreGraphics
import GestoCore
import Testing

@Suite("Overlay geometry")
struct OverlayGeometryTests {
    @Test func flipsYAgainstPrimaryHeight() {
        #expect(OverlayGeometry.appKitPoint(GesturePoint(x: 100, y: 0, timestamp: 0), primaryScreenHeight: 1080) == CGPoint(x: 100, y: 1080))
        #expect(OverlayGeometry.appKitPoint(GesturePoint(x: 100, y: 1080, timestamp: 0), primaryScreenHeight: 1080) == CGPoint(x: 100, y: 0))
    }

    @Test func screenAbovePrimaryMapsAboveTheTop() {
        let point = OverlayGeometry.appKitPoint(GesturePoint(x: 10, y: -200, timestamp: 0), primaryScreenHeight: 1080)
        #expect(point.y > 1080)
    }

    @Test func screenLeftOfPrimaryKeepsNegativeX() {
        let point = OverlayGeometry.appKitPoint(GesturePoint(x: -300, y: 100, timestamp: 0), primaryScreenHeight: 1080)
        #expect(point.x == -300)
    }

    @Test func localPointSubtractsFrameOrigin() {
        let frame = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let local = OverlayGeometry.localPoint(GesturePoint(x: -1820, y: 100, timestamp: 0), primaryScreenHeight: 1080, in: frame)
        #expect(local == CGPoint(x: 100, y: 980))
    }

    @Test func indexOfScreenPrefersContainingFrame() {
        let frames = [CGRect(x: 0, y: 0, width: 100, height: 100), CGRect(x: 100, y: 0, width: 100, height: 100)]
        #expect(OverlayGeometry.indexOfScreen(containing: CGPoint(x: 150, y: 50), in: frames) == 1)
    }

    @Test func indexOfScreenFallsBackToNearestFrame() {
        let frames = [CGRect(x: 0, y: 0, width: 100, height: 100), CGRect(x: 200, y: 0, width: 100, height: 100)]
        #expect(OverlayGeometry.indexOfScreen(containing: CGPoint(x: 160, y: 50), in: frames) == 1)
        #expect(OverlayGeometry.indexOfScreen(containing: CGPoint(x: 90, y: 50), in: frames) == 0)
    }

    @Test func indexOfScreenIsNilWithoutFrames() {
        #expect(OverlayGeometry.indexOfScreen(containing: .zero, in: []) == nil)
    }

    @Test func hudFrameIsCenteredAboveVisibleBottom() {
        let visible = CGRect(x: 0, y: 80, width: 1000, height: 820)
        let frame = OverlayGeometry.hudFrame(contentSize: CGSize(width: 200, height: 60), in: visible, bottomMargin: 24)
        #expect(frame == CGRect(x: 400, y: 104, width: 200, height: 60))
    }

    @Test func hudFrameClampsWidthToVisibleWidth() {
        let visible = CGRect(x: 0, y: 0, width: 300, height: 800)
        let frame = OverlayGeometry.hudFrame(contentSize: CGSize(width: 500, height: 60), in: visible, bottomMargin: 24)
        #expect(frame.width == 300)
        #expect(frame.minX == 0)
    }

    @Test func hudFrameIsWholePoints() {
        let visible = CGRect(x: 0, y: 0, width: 1001, height: 800)
        let frame = OverlayGeometry.hudFrame(contentSize: CGSize(width: 201.4, height: 60.6), in: visible, bottomMargin: 24.3)
        #expect(frame == frame.integral)
    }

    // MARK: - overlayFrame (issue #177)

    @Test func overlayFrameBottomCenterEqualsHudFrame() {
        let visible = CGRect(x: 0, y: 80, width: 1000, height: 820)
        let content = CGSize(width: 200, height: 60)
        let frame = OverlayGeometry.overlayFrame(contentSize: content, position: .bottomCenter, pointer: nil, in: visible)
        #expect(frame == OverlayGeometry.hudFrame(contentSize: content, in: visible, bottomMargin: 24))
    }

    @Test func overlayFrameTopLeftIsInsideTheMarginInAppKitSpace() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = OverlayGeometry.overlayFrame(
            contentSize: CGSize(width: 200, height: 60),
            position: OverlayPreset.topLeft.position,
            pointer: nil,
            in: visible
        )
        // AppKit y grows upward: 24 below the top edge is maxY - 24 - height.
        #expect(frame == CGRect(x: 24, y: 816, width: 200, height: 60))
    }

    @Test func overlayFramePointerOnASecondaryScreen() {
        let visible = CGRect(x: -1440, y: 0, width: 1440, height: 900)
        let frame = OverlayGeometry.overlayFrame(
            contentSize: CGSize(width: 200, height: 60),
            position: .pointer,
            pointer: CGPoint(x: -1340, y: 800),
            in: visible
        )
        // The pointer is 100 right of and 100 below the screen's top-left; the overlay sits 24 further on.
        #expect(frame == CGRect(x: -1316, y: 716, width: 200, height: 60))
    }

    @Test func overlayFramePointerIsClampedIntoTheVisibleFrame() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = OverlayGeometry.overlayFrame(
            contentSize: CGSize(width: 200, height: 60),
            position: .pointer,
            pointer: CGPoint(x: 1430, y: 5),
            in: visible
        )
        #expect(frame == CGRect(x: 1240, y: 0, width: 200, height: 60))
    }

    @Test func overlayFrameWithoutAPointerFallsBackToBottomCenter() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let content = CGSize(width: 200, height: 60)
        let fallback = OverlayGeometry.overlayFrame(contentSize: content, position: .pointer, pointer: nil, in: visible)
        #expect(fallback == OverlayGeometry.overlayFrame(contentSize: content, position: .bottomCenter, pointer: nil, in: visible))
    }

    // MARK: - menuFrame

    private let panel = CGSize(width: 482, height: 140)
    private let visible = CGRect(x: 0, y: 80, width: 1000, height: 820)

    @Test func menuFrameIsCenteredWhenItFits() {
        let frame = OverlayGeometry.menuFrame(size: panel, centeredAt: CGPoint(x: 500, y: 400), in: visible)
        #expect(frame == CGRect(x: 259, y: 330, width: 482, height: 140))
    }

    @Test func menuFrameIsClampedAtEveryEdge() {
        let left = OverlayGeometry.menuFrame(size: panel, centeredAt: CGPoint(x: 10, y: 400), in: visible)
        #expect(left.minX == visible.minX)
        let right = OverlayGeometry.menuFrame(size: panel, centeredAt: CGPoint(x: 995, y: 400), in: visible)
        #expect(right.maxX == visible.maxX)
        let bottom = OverlayGeometry.menuFrame(size: panel, centeredAt: CGPoint(x: 500, y: 85), in: visible)
        #expect(bottom.minY == visible.minY)
        let top = OverlayGeometry.menuFrame(size: panel, centeredAt: CGPoint(x: 500, y: 895), in: visible)
        #expect(top.maxY == visible.maxY)
    }

    @Test func menuFrameIsWholePoints() {
        let frame = OverlayGeometry.menuFrame(size: panel, centeredAt: CGPoint(x: 500.4, y: 400.6), in: visible)
        #expect(frame == frame.integral)
    }

    @Test func menuFrameStaysOnTheScreenAnchoredAtItsOriginWhenTooLarge() {
        let small = CGRect(x: 100, y: 100, width: 300, height: 100)
        let frame = OverlayGeometry.menuFrame(size: panel, centeredAt: CGPoint(x: 250, y: 150), in: small)
        #expect(frame.minX == small.minX)
        #expect(frame.minY == small.minY)
    }

    @Test func menuFrameKeepsASecondScreenToTheLeftIntact() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let frame = OverlayGeometry.menuFrame(size: panel, centeredAt: CGPoint(x: -1900, y: 500), in: left)
        #expect(frame.minX == -1920)
        #expect(frame.maxX <= 0)
    }

    // MARK: - menuCenter

    private let ringSize = CGSize(width: 224, height: 224)
    private let primaryHeight: CGFloat = 1000
    private func anchor(_ x: Double, _ y: Double) -> GesturePoint { GesturePoint(x: x, y: y, timestamp: 7) }

    private func center(_ point: GesturePoint, screens: [CGRect], visible: [CGRect]) -> GesturePoint {
        OverlayGeometry.menuCenter(
            for: point, size: ringSize, primaryScreenHeight: primaryHeight, screenFrames: screens, visibleFrames: visible
        )
    }

    private let screen = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    private let screenVisible = CGRect(x: 0, y: 0, width: 1600, height: 975)

    @Test func menuCenterIsTheAnchorWhenTheRingFits() {
        let result = center(anchor(800, 500), screens: [screen], visible: [screenVisible])
        #expect(result == anchor(800, 500))
    }

    @Test func menuCenterIsClampedAtEveryEdge() {
        // Left and right edge.
        #expect(center(anchor(10, 500), screens: [screen], visible: [screenVisible]).x == 112)
        #expect(center(anchor(1595, 500), screens: [screen], visible: [screenVisible]).x == 1600 - 112)
        // Top of the screen (y small, y down): the visible frame ends at AppKit y 975.
        #expect(center(anchor(800, 5), screens: [screen], visible: [screenVisible]).y == 25 + 112)
        // Bottom edge.
        #expect(center(anchor(800, 995), screens: [screen], visible: [screenVisible]).y == 1000 - 112)
    }

    @Test func menuCenterKeepsTheAnchorsTimestamp() {
        #expect(center(anchor(10, 5), screens: [screen], visible: [screenVisible]).timestamp == 7)
    }

    @Test func menuCenterOnASecondScreenWithNegativeOrigin() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1000)
        let result = center(anchor(-1915, 500), screens: [screen, left], visible: [screenVisible, left])
        #expect(result.x == -1920 + 112)
        #expect(result.y == 500)
    }

    @Test func menuCenterWithoutScreensIsTheAnchor() {
        #expect(center(anchor(3, 4), screens: [], visible: []) == anchor(3, 4))
    }

    // MARK: - menuCenter on stacked screens

    /// Primary screen (AppKit y 0..1000) with a second screen above it (AppKit y 1000..2000).
    private let stackedScreens = [CGRect(x: 0, y: 0, width: 1600, height: 1000), CGRect(x: 0, y: 1000, width: 1600, height: 1000)]

    @Test func theFirstRowOfThePrimaryScreenStaysOnThePrimaryScreen() {
        // CG y == 0 is the top row of the primary screen, not the screen above it.
        let result = center(anchor(800, 0), screens: stackedScreens, visible: stackedScreens)
        #expect(result.y == 112)
    }

    @Test func theLastRowOfTheScreenAboveStaysOnTheScreenAbove() {
        // CG y == -1 is the bottom row of the upper screen (CG y -1000..0): it is clamped upwards, into that screen.
        let result = center(anchor(800, -1), screens: stackedScreens, visible: stackedScreens)
        #expect(result.y == -112)
    }

    @Test func aScreenBelowTheFirstRowBelongsToThatScreen() {
        let below = [CGRect(x: 0, y: 0, width: 1600, height: 1000), CGRect(x: 0, y: -1000, width: 1600, height: 1000)]
        // CG y == 1000 is the first row of the screen below the primary one.
        let result = center(anchor(800, 1000), screens: below, visible: below)
        #expect(result.y == 1000 + 112)
    }

    @Test func aFractionalAnchorGivesTheCentreOfTheFrameTheSurfaceDraws() {
        let result = center(anchor(800.4, 500.6), screens: [screen], visible: [screenVisible])
        let frame = OverlayGeometry.menuFrame(
            size: ringSize,
            centeredAt: OverlayGeometry.appKitPoint(anchor(800.4, 500.6), primaryScreenHeight: primaryHeight),
            in: screenVisible
        )
        #expect(result.x == Double(frame.midX))
        #expect(result.y == Double(primaryHeight - frame.midY))
        // Idempotent: centring on the returned centre changes nothing.
        #expect(center(result, screens: [screen], visible: [screenVisible]) == result)
    }

    @Test func anAnchorOutsideEveryScreenIsClampedToTheNearestOne() {
        let result = center(anchor(5000, 500), screens: [screen], visible: [screenVisible])
        #expect(result.x == 1600 - 112)
    }
}

@Suite("HUD layout")
struct HUDLayoutTests {
    private func layout(
        title: CGSize,
        hints: [CGSize] = [],
        maximumWidth: CGFloat = 1000
    ) -> HUDLayout {
        OverlayGeometry.hudLayout(
            titleSize: title,
            hintSizes: hints,
            paddingX: 16,
            paddingY: 10,
            hintSpacing: 4,
            minimumWidth: 64,
            maximumWidth: maximumWidth
        )
    }

    @Test func withoutHintsMatchesSingleLine() {
        let result = layout(title: CGSize(width: 100, height: 34))
        #expect(result.contentSize == CGSize(width: 132, height: 54))
        #expect(result.titleFrame == CGRect(x: 16, y: 10, width: 100, height: 34))
        #expect(result.hintFrames.isEmpty)
    }

    @Test func hintsStackBelowTitle() {
        let result = layout(
            title: CGSize(width: 60, height: 34),
            hints: [CGSize(width: 200, height: 18), CGSize(width: 150, height: 18)]
        )
        #expect(result.contentSize == CGSize(width: 232, height: 98))
        #expect(result.titleFrame == CGRect(x: 86, y: 54, width: 60, height: 34))
        #expect(result.hintFrames == [
            CGRect(x: 16, y: 32, width: 200, height: 18),
            CGRect(x: 16, y: 10, width: 150, height: 18),
        ])
    }

    @Test func clampsToMaximumWidthAndTruncatesHints() {
        let result = layout(
            title: CGSize(width: 60, height: 34),
            hints: [CGSize(width: 200, height: 18)],
            maximumWidth: 120
        )
        #expect(result.contentSize == CGSize(width: 120, height: 76))
        #expect(result.titleFrame.minX == 30)
        #expect(result.hintFrames == [CGRect(x: 16, y: 10, width: 88, height: 18)])
    }

    @Test func appliesMinimumWidth() {
        let result = layout(title: CGSize(width: 20, height: 34))
        #expect(result.contentSize == CGSize(width: 64, height: 54))
        #expect(result.titleFrame == CGRect(x: 22, y: 10, width: 20, height: 34))
    }

    @Test func framesAreWholePoints() {
        let result = layout(
            title: CGSize(width: 60.4, height: 33.2),
            hints: [CGSize(width: 150.6, height: 17.5)],
            maximumWidth: 999.7
        )
        #expect(result.contentSize == CGSize(width: 183, height: 76))
        #expect(result.titleFrame == CGRect(x: 61, y: 32, width: 61, height: 34))
        #expect(result.hintFrames == [CGRect(x: 16, y: 10, width: 151, height: 18)])
        #expect(result.titleFrame == result.titleFrame.integral)
        for frame in result.hintFrames {
            #expect(frame == frame.integral)
        }
    }

    @Test func unboundedWidthKeepsFullLabelWidths() {
        let result = OverlayGeometry.hudLayout(
            titleSize: CGSize(width: 400, height: 34),
            hintSizes: [CGSize(width: 300, height: 18)],
            paddingX: 16,
            paddingY: 10,
            hintSpacing: 4,
            minimumWidth: 64,
            maximumWidth: .greatestFiniteMagnitude
        )
        #expect(result.contentSize.width == 432)
        #expect(result.titleFrame.width == 400)
        #expect(result.hintFrames[0].width == 300)
    }

    @Test func narrowHintBlockIsCentered() {
        let result = layout(
            title: CGSize(width: 300, height: 34),
            hints: [CGSize(width: 100, height: 18)]
        )
        #expect(result.contentSize.width == 332)
        #expect(result.hintFrames[0].minX == 116)
    }

    @Test func clampsToMaximumWidthAndTruncatesTitle() {
        let result = layout(
            title: CGSize(width: 200, height: 34),
            hints: [CGSize(width: 40, height: 18)],
            maximumWidth: 120
        )
        #expect(result.contentSize == CGSize(width: 120, height: 76))
        #expect(result.titleFrame == CGRect(x: 16, y: 32, width: 88, height: 34))
        #expect(result.hintFrames == [CGRect(x: 40, y: 10, width: 40, height: 18)])
    }

    // MARK: - HUD gesture row (issue #305)

    @Test func rowSizeWithoutName() {
        let size = OverlayGeometry.hudGestureRowSize(leadingSize: CGSize(width: 34, height: 34), nameSize: nil, spacing: 10)
        #expect(size == CGSize(width: 34, height: 34))
    }

    @Test func rowSizeWithName() {
        let size = OverlayGeometry.hudGestureRowSize(
            leadingSize: CGSize(width: 34, height: 34),
            nameSize: CGSize(width: 80.2, height: 26.4),
            spacing: 10
        )
        #expect(size == CGSize(width: 125, height: 34))
    }

    @Test func rowFramesCentreVertically() {
        let row = CGRect(x: 16, y: 10, width: 125, height: 34)
        let frames = OverlayGeometry.hudGestureRowFrames(
            in: row,
            leadingSize: CGSize(width: 34, height: 34),
            nameSize: CGSize(width: 80.2, height: 26.4),
            spacing: 10
        )
        #expect(frames.leading == CGRect(x: 16, y: 10, width: 34, height: 34))
        // Name height 27 (26.4 rounded up), centred on midY 27: 27 - 13.5 = 13.5, rounded down to 13.
        #expect(frames.name == CGRect(x: 60, y: 13, width: 81, height: 27))
    }

    @Test func nameWidthClampsInANarrowRow() throws {
        let row = CGRect(x: 0, y: 0, width: 60, height: 34)
        let frames = OverlayGeometry.hudGestureRowFrames(
            in: row,
            leadingSize: CGSize(width: 34, height: 34),
            nameSize: CGSize(width: 80.2, height: 26.4),
            spacing: 10
        )
        // Name starts at 0 + 34 + 10 = 44; the row ends at 60, so the name is 60 - 44 = 16 wide.
        let name = try #require(frames.name)
        #expect(name.minX == 44)
        #expect(name.width == 16)
    }
}
