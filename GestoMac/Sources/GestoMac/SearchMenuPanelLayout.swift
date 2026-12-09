import CoreGraphics
import GestoCore

/// Pure layout of the search menu panel (issue #229). The list geometry comes from `SearchMenuLayout`
/// in GestoCore; this type only converts it to AppKit's bottom-left origin for the panel frame.
enum SearchMenuPanelLayout {
    static let layout = SearchMenuLayout.standard
    static let cornerRadius: CGFloat = 10

    /// Size of a panel with `rowCount` rows.
    static func panelSize(rowCount: Int) -> CGSize {
        CGSize(width: layout.width, height: layout.height(rowCount: rowCount))
    }

    /// AppKit frame (y up, origin at the panel's bottom-left) of `row` inside a panel with `rowCount` rows.
    static func rowFrame(_ row: Int, rowCount: Int) -> CGRect {
        let frame = layout.rowFrame(row)
        let panelHeight = layout.height(rowCount: rowCount)
        return CGRect(
            x: CGFloat(frame.x),
            y: CGFloat(panelHeight - frame.y - frame.height),
            width: CGFloat(frame.width),
            height: CGFloat(frame.height)
        )
    }
}
