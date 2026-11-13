import CoreGraphics
import GestoCore

/// Fixed geometry of the menu panel: a 3×3 grid whose eight outer cells are the eight directions
/// (compass layout) and whose center shows the title. Pure math, so it is unit-tested.
enum MenuPanelLayout {
    static let cellSize = CGSize(width: 150, height: 36)
    static let spacing: CGFloat = 6
    static let padding: CGFloat = 10

    /// 3 cells and 2 gaps plus the padding on both sides, in each dimension.
    static var panelSize: CGSize {
        CGSize(
            width: 3 * cellSize.width + 2 * spacing + 2 * padding,
            height: 3 * cellSize.height + 2 * spacing + 2 * padding
        )
    }

    /// Grid cell of a direction: column 0...2 left to right, row 0...2 top to bottom. (1, 1) is the center.
    static func gridPosition(for direction: MenuDirection) -> (column: Int, row: Int) {
        switch direction {
        case .upLeft: (0, 0)
        case .up: (1, 0)
        case .upRight: (2, 0)
        case .left: (0, 1)
        case .right: (2, 1)
        case .downLeft: (0, 2)
        case .down: (1, 2)
        case .downRight: (2, 2)
        }
    }

    /// Frame inside the panel content in AppKit coordinates (origin bottom-left, y up), so row 0 is the highest.
    static func cellFrame(column: Int, row: Int) -> CGRect {
        CGRect(
            x: padding + CGFloat(column) * (cellSize.width + spacing),
            y: padding + CGFloat(2 - row) * (cellSize.height + spacing),
            width: cellSize.width,
            height: cellSize.height
        )
    }

    static func cellFrame(for direction: MenuDirection) -> CGRect {
        let position = gridPosition(for: direction)
        return cellFrame(column: position.column, row: position.row)
    }

    static var centerFrame: CGRect { cellFrame(column: 1, row: 1) }
}
