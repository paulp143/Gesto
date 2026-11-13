import CoreGraphics
import GestoCore
import Testing

@Suite("Menu panel layout")
struct MenuPanelLayoutTests {
    @Test func panelSize() {
        #expect(MenuPanelLayout.panelSize == CGSize(width: 482, height: 140))
    }

    @Test func everyDirectionHasItsOwnCellAndNoneIsTheCenter() {
        let positions = MenuDirection.allCases.map { MenuPanelLayout.gridPosition(for: $0) }
        let unique = Set(positions.map { "\($0.column),\($0.row)" })
        #expect(unique.count == 8)
        #expect(!positions.contains { $0.column == 1 && $0.row == 1 })
        #expect(positions.allSatisfy { (0...2).contains($0.column) && (0...2).contains($0.row) })
    }

    @Test(arguments: [
        (MenuDirection.up, 1, 0),
        (.upRight, 2, 0),
        (.right, 2, 1),
        (.downRight, 2, 2),
        (.down, 1, 2),
        (.downLeft, 0, 2),
        (.left, 0, 1),
        (.upLeft, 0, 0),
    ] as [(MenuDirection, Int, Int)])
    func gridPositions(direction: MenuDirection, column: Int, row: Int) {
        let position = MenuPanelLayout.gridPosition(for: direction)
        #expect(position.column == column)
        #expect(position.row == row)
    }

    @Test func appKitYPointsUpSoUpIsAboveDown() {
        #expect(MenuPanelLayout.cellFrame(for: .up).minY > MenuPanelLayout.cellFrame(for: .down).minY)
        #expect(MenuPanelLayout.cellFrame(for: .left).minX < MenuPanelLayout.cellFrame(for: .right).minX)
    }

    @Test func cellsStayInsideThePanelAndDoNotOverlap() {
        let panel = CGRect(origin: .zero, size: MenuPanelLayout.panelSize)
        var frames = MenuDirection.allCases.map { MenuPanelLayout.cellFrame(for: $0) }
        frames.append(MenuPanelLayout.centerFrame)
        #expect(frames.allSatisfy { panel.contains($0) })
        for (index, frame) in frames.enumerated() {
            for other in frames[(index + 1)...] {
                #expect(!frame.intersects(other), "\(frame) overlaps \(other)")
            }
        }
    }

    @Test func centerFrameIsTheMiddleCell() {
        #expect(MenuPanelLayout.centerFrame == MenuPanelLayout.cellFrame(column: 1, row: 1))
        #expect(MenuPanelLayout.centerFrame.size == MenuPanelLayout.cellSize)
    }

    @Test func cellFrameValues() {
        // padding 10, cell 150×36, spacing 6: top-left cell is the highest row.
        #expect(MenuPanelLayout.cellFrame(column: 0, row: 0) == CGRect(x: 10, y: 94, width: 150, height: 36))
        #expect(MenuPanelLayout.cellFrame(column: 2, row: 2) == CGRect(x: 322, y: 10, width: 150, height: 36))
    }
}
