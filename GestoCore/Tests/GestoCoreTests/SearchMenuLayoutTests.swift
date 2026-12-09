import Testing
@testable import GestoCore

@Suite("SearchMenuLayout")
struct SearchMenuLayoutTests {
    private let layout = SearchMenuLayout.standard
    private let origin = GesturePoint(x: 100, y: 100, timestamp: 0)

    private func point(dx: Double, dy: Double) -> GesturePoint {
        GesturePoint(x: 100 + dx, y: 100 + dy, timestamp: 0)
    }

    @Test func heightIncludesPadding() {
        #expect(layout.height(rowCount: 0) == 12)
        #expect(layout.height(rowCount: 3) == 96)
    }

    @Test func rowInsideFirstRow() {
        #expect(layout.row(at: point(dx: 110, dy: 20), origin: origin, rowCount: 3) == 0)
    }

    @Test func rowBoundariesAreTopInclusive() {
        // Row 0 spans y 6 ..< 34 relative to the origin.
        #expect(layout.row(at: point(dx: 110, dy: 6), origin: origin, rowCount: 3) == 0)
        #expect(layout.row(at: point(dx: 110, dy: 33.9), origin: origin, rowCount: 3) == 0)
        #expect(layout.row(at: point(dx: 110, dy: 34), origin: origin, rowCount: 3) == 1)
    }

    @Test func horizontalPaddingIsNotARow() {
        #expect(layout.row(at: point(dx: 5.9, dy: 20), origin: origin, rowCount: 3) == nil)
        #expect(layout.row(at: point(dx: 6, dy: 20), origin: origin, rowCount: 3) == 0)
        #expect(layout.row(at: point(dx: 213.9, dy: 20), origin: origin, rowCount: 3) == 0)
        #expect(layout.row(at: point(dx: 214, dy: 20), origin: origin, rowCount: 3) == nil)
    }

    @Test func verticalPaddingIsNotARow() {
        #expect(layout.row(at: point(dx: 110, dy: 5.9), origin: origin, rowCount: 3) == nil)
    }

    @Test func lastRowEndsAtRowCount() {
        // Three rows occupy y 6 ..< 90.
        #expect(layout.row(at: point(dx: 110, dy: 89.9), origin: origin, rowCount: 3) == 2)
        #expect(layout.row(at: point(dx: 110, dy: 90), origin: origin, rowCount: 3) == nil)
    }

    @Test func noRowsGivesNil() {
        #expect(layout.row(at: point(dx: 110, dy: 20), origin: origin, rowCount: 0) == nil)
    }

    @Test func outsideTheBlockGivesNil() {
        #expect(layout.row(at: point(dx: -1, dy: 20), origin: origin, rowCount: 3) == nil)
        #expect(layout.row(at: point(dx: 110, dy: -1), origin: origin, rowCount: 3) == nil)
    }

    @Test func nonFiniteInputGivesNil() {
        let nan = GesturePoint(x: .nan, y: 100, timestamp: 0)
        let infinite = GesturePoint(x: .infinity, y: 100, timestamp: 0)
        #expect(layout.row(at: nan, origin: origin, rowCount: 3) == nil)
        #expect(layout.row(at: infinite, origin: origin, rowCount: 3) == nil)
        #expect(layout.row(at: point(dx: 110, dy: 20), origin: nan, rowCount: 3) == nil)
    }

    @Test func rowFrameIsRelativeAndInsidePadding() {
        #expect(layout.rowFrame(0) == OverlayRect(x: 6, y: 6, width: 208, height: 28))
        #expect(layout.rowFrame(2) == OverlayRect(x: 6, y: 62, width: 208, height: 28))
    }
}
