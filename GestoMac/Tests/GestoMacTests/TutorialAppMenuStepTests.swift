import GestoCore
import Testing

@MainActor
@Suite("Tutorial app menu grid")
struct TutorialAppMenuStepTests {
    /// Sign of an offset with a dead zone, so rounding noise of the trigonometry is ignored.
    private func sign(_ value: Double) -> Int {
        value > 0.5 ? 1 : (value < -0.5 ? -1 : 0)
    }

    @Test("every direction appears exactly once")
    func everyDirectionAppearsOnce() {
        let cells = TutorialAppMenuGridLayout.rows.flatMap { $0 }.compactMap { $0 }
        #expect(cells.count == 8)
        for direction in MenuDirection.allCases {
            #expect(cells.filter { $0 == direction }.count == 1)
        }
    }

    @Test("the centre is empty")
    func centreIsEmpty() {
        #expect(TutorialAppMenuGridLayout.direction(row: 1, column: 1) == nil)
    }

    @Test("cells outside the grid are nil", arguments: [(-1, 0), (0, -1), (3, 0), (0, 3)])
    func outOfRangeCellsAreNil(row: Int, column: Int) {
        #expect(TutorialAppMenuGridLayout.direction(row: row, column: column) == nil)
    }

    @Test("cells match the real ring geometry")
    func cellsMatchTheRealRingGeometry() {
        for (row, cells) in TutorialAppMenuGridLayout.rows.enumerated() {
            for (column, cell) in cells.enumerated() {
                guard let direction = cell else { continue }
                let offset = AppMenuRing.standard.iconCenterOffset(for: direction)
                #expect(column - 1 == sign(offset.dx))
                #expect(row - 1 == sign(offset.dy))
            }
        }
    }

    @Test("the grid fits the practice area")
    func gridFitsThePracticeArea() {
        #expect(TutorialAppMenuGridLayout.gridSide <= 250)
    }
}
