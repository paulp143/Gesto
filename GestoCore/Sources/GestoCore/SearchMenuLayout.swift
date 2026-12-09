/// List geometry of the search menu (issue #229), shared by hit-testing here and drawing on the
/// platforms. Coordinates are y-down, the same convention as `GesturePoint`. O(1) per call.
public struct SearchMenuLayout: Sendable, Equatable {
    public static let standard = SearchMenuLayout(width: 220, rowHeight: 28, padding: 6)
    /// Gap between the pointer and the block's top-left corner.
    public static let pointerOffset: Double = 4

    public let width: Double
    public let rowHeight: Double
    public let padding: Double

    public init(width: Double, rowHeight: Double, padding: Double) {
        self.width = width
        self.rowHeight = rowHeight
        self.padding = padding
    }

    /// Height of a block with `rowCount` rows, padding included.
    public func height(rowCount: Int) -> Double {
        2 * padding + Double(max(rowCount, 0)) * rowHeight
    }

    /// The row under `point` for a block whose top-left corner is `origin`. Rows span the block
    /// width minus the padding on both sides. `nil` outside the rows, in the padding, for
    /// non-finite input, or for a row index past `rowCount`.
    public func row(at point: GesturePoint, origin: GesturePoint, rowCount: Int) -> Int? {
        guard rowCount > 0,
              point.x.isFinite, point.y.isFinite, origin.x.isFinite, origin.y.isFinite else { return nil }
        let dx = point.x - origin.x
        let dy = point.y - origin.y
        guard dx >= padding, dx < width - padding, dy >= padding else { return nil }
        let position = (dy - padding) / rowHeight
        guard position < Double(rowCount) else { return nil }
        return Int(position)
    }

    /// Frame of `row` relative to the block's top-left corner (y-down).
    public func rowFrame(_ row: Int) -> OverlayRect {
        OverlayRect(
            x: padding,
            y: padding + Double(row) * rowHeight,
            width: width - 2 * padding,
            height: rowHeight
        )
    }
}
