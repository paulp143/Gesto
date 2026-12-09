import CoreGraphics
import GestoCore
import Testing

@Suite("Search menu placement")
struct SearchMenuPlacementTests {
    /// One 1000×800 primary screen, no menu bar or dock, primary height 800.
    private let primaryFrame = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let size = CGSize(width: 220, height: 96)

    private func origin(_ anchor: GesturePoint, screens: [CGRect] = [CGRect(x: 0, y: 0, width: 1000, height: 800)],
                        visible: [CGRect]? = nil, size: CGSize? = nil) -> GesturePoint {
        OverlayGeometry.searchMenuOrigin(
            for: anchor,
            size: size ?? self.size,
            primaryScreenHeight: 800,
            screenFrames: screens,
            visibleFrames: visible ?? screens
        )
    }

    private func point(_ x: Double, _ y: Double) -> GesturePoint {
        GesturePoint(x: x, y: y, timestamp: 1)
    }

    @Test func originIsRightBelowThePointer() {
        let result = origin(point(100, 100))
        #expect(result == point(104, 104))
    }

    @Test func keepsTheAnchorTimestamp() {
        #expect(origin(GesturePoint(x: 100, y: 100, timestamp: 7)).timestamp == 7)
    }

    @Test func shiftsIntoTheRightEdge() {
        #expect(origin(point(900, 100)).x == 780)
    }

    @Test func shiftsIntoTheBottomEdge() {
        #expect(origin(point(100, 780)).y == 704)
    }

    @Test func roundsToWholePoints() {
        #expect(origin(point(100.4, 100.6)) == point(104, 105))
    }

    @Test func pointerOutsideAllScreensUsesTheNearestScreen() {
        // Same rule as `menuCenter`: the nearest screen is chosen, then the menu is kept inside it.
        #expect(origin(point(5000, 5000)) == point(780, 704))
    }

    @Test func noScreensReturnsAnchor() {
        let anchor = point(100, 100)
        #expect(origin(anchor, screens: [], visible: []) == anchor)
    }

    @Test func choosesTheScreenOfTheAnchor() {
        // A second screen to the right, 800×600, whose top edge is 200 points below the primary top.
        let second = CGRect(x: 1000, y: 0, width: 800, height: 600)
        let result = OverlayGeometry.searchMenuOrigin(
            for: point(1100, 250),
            size: size,
            primaryScreenHeight: 800,
            screenFrames: [primaryFrame, second],
            visibleFrames: [primaryFrame, second]
        )
        #expect(result == point(1104, 254))
    }

    @Test func largerThanScreenIsPinnedToTheLowerEdge() {
        let wide = CGSize(width: 2000, height: 96)
        #expect(origin(point(100, 100), size: wide).x == 0)
    }

    @Test func panelSizeFollowsRowCount() {
        #expect(SearchMenuPanelLayout.panelSize(rowCount: 0) == CGSize(width: 220, height: 12))
        #expect(SearchMenuPanelLayout.panelSize(rowCount: 3) == CGSize(width: 220, height: 96))
    }

    @Test func rowFramesAreFlippedToAppKit() {
        // Panel of 3 rows, 96 points high: row 0 sits at the top, so its bottom-left y is 96 - 6 - 28 = 62.
        #expect(SearchMenuPanelLayout.rowFrame(0, rowCount: 3) == CGRect(x: 6, y: 62, width: 208, height: 28))
        #expect(SearchMenuPanelLayout.rowFrame(2, rowCount: 3) == CGRect(x: 6, y: 6, width: 208, height: 28))
    }
}
