import Testing
@testable import GestoCore

@Suite("MenuDirection")
struct MenuDirectionTests {
    @Test func rawValuesAreStableAndInSlotOrder() {
        #expect(MenuDirection.allCases.map(\.rawValue)
            == ["up", "upRight", "right", "downRight", "down", "downLeft", "left", "upLeft"])
    }

    @Test func slotIndexEqualsPositionInAllCases() {
        for (index, direction) in MenuDirection.allCases.enumerated() {
            #expect(direction.slotIndex == index)
        }
    }

    @Test func symbolsAreClockwiseArrows() {
        #expect(String(MenuDirection.allCases.map(\.symbol)) == "↑↗→↘↓↙←↖")
    }

    @Test func isDiagonalOnlyForInBetweenDirections() {
        let diagonals = MenuDirection.allCases.filter(\.isDiagonal)
        #expect(diagonals == [.upRight, .downRight, .downLeft, .upLeft])
    }

    @Test(arguments: Direction.allCases)
    func initFromMainDirectionKeepsName(direction: Direction) {
        let menu = MenuDirection(direction)
        #expect(menu.rawValue == direction.rawValue)
        #expect(!menu.isDiagonal)
    }
}
