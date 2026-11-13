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
}

