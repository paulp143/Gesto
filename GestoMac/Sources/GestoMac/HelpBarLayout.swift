import CoreGraphics

/// Panel-local frames (AppKit, y up) of the help bar entries (issue #28), filled column by
/// column, top to bottom. All values are whole points.
struct HelpBarLayout: Equatable {
    let contentSize: CGSize
    /// One frame per entry size, in input order.
    let entryFrames: [CGRect]

    static let rowsPerColumn = 3

    /// Entry i goes to column i / rowsPerColumn, row i % rowsPerColumn (row 0 on top). Column width
    /// is the widest entry of that column (rounded up), capped at
    /// floor((maximumWidth - 2 * paddingX - (columns - 1) * columnSpacing) / columns). Row height is
    /// the tallest entry (rounded up). Empty input gives a size of 2 * padding and no frames.
    static func make(
        entrySizes: [CGSize],
        rowsPerColumn: Int = HelpBarLayout.rowsPerColumn,
        paddingX: CGFloat,
        paddingY: CGFloat,
        columnSpacing: CGFloat,
        rowSpacing: CGFloat,
        maximumWidth: CGFloat
    ) -> HelpBarLayout {
        let padX = ceil(paddingX)
        let padY = ceil(paddingY)
        let colSpace = ceil(columnSpacing)
        let rowSpace = ceil(rowSpacing)
        let rows = max(1, rowsPerColumn)
        let count = entrySizes.count
        guard count > 0 else {
            return HelpBarLayout(
                contentSize: CGSize(width: 2 * padX, height: 2 * padY),
                entryFrames: []
            )
        }
        let columns = (count + rows - 1) / rows
        let usedRows = min(count, rows)

        let maxHeight = entrySizes.map(\.height).max() ?? 0
        let rowHeight = ceil(maxHeight)

        var columnWidths: [CGFloat] = []
        for c in 0..<columns {
            let start = c * rows
            let end = min(start + rows, count)
            let colMaxWidth = entrySizes[start..<end].map(\.width).max() ?? 0
            columnWidths.append(ceil(colMaxWidth))
        }

        var cap = floor((maximumWidth - 2 * padX - CGFloat(columns - 1) * colSpace) / CGFloat(columns))
        cap = max(cap, 0)
        for c in 0..<columns {
            columnWidths[c] = min(columnWidths[c], cap)
        }

        let height = 2 * padY + CGFloat(usedRows) * rowHeight + CGFloat(usedRows - 1) * rowSpace
        let width = 2 * padX + columnWidths.reduce(0, +) + CGFloat(columns - 1) * colSpace

        var frames: [CGRect] = []
        frames.reserveCapacity(count)
        for i in 0..<count {
            let c = i / rows
            let r = i % rows
            let precedingWidth = columnWidths[0..<c].reduce(0, +)
            let x = padX + precedingWidth + CGFloat(c) * colSpace
            let y = height - padY - CGFloat(r + 1) * rowHeight - CGFloat(r) * rowSpace
            frames.append(CGRect(x: x, y: y, width: columnWidths[c], height: rowHeight))
        }

        return HelpBarLayout(
            contentSize: CGSize(width: width, height: height),
            entryFrames: frames
        )
    }
}
