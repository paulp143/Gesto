import AppKit
import GestoCore

/// 3×3 grid of the app-menu step (issue #101), laid out like the real ring: row 0 on top,
/// column 0 on the left, the centre is the pointer. Pure, O(1).
enum TutorialAppMenuGridLayout {
    static let rows: [[MenuDirection?]] = [
        [.upLeft, .up, .upRight],
        [.left, nil, .right],
        [.downLeft, .down, .downRight],
    ]
    /// Fixed sizes; the grid never changes the window height (see `TutorialView.height`).
    static let cellSize: CGFloat = 76
    static let spacing: CGFloat = 6
    /// Side length of the whole grid: 3 × 76 + 2 × 6 = 240.
    static var gridSide: CGFloat { 3 * cellSize + 2 * spacing }

    /// Direction of the cell; `nil` for the centre and for cells outside 0...2.
    static func direction(row: Int, column: Int) -> MenuDirection? {
        guard rows.indices.contains(row), rows[row].indices.contains(column) else { return nil }
        return rows[row][column]
    }
}
