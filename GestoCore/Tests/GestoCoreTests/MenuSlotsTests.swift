import Testing
@testable import GestoCore

@Suite("Menu slots")
struct MenuSlotsTests {
    @Test func slotsAlwaysHaveEightPositions() {
        let empty = MenuSlots<Int>.empty
        #expect(MenuDirection.allCases.count == 8)
        #expect(MenuDirection.allCases.allSatisfy { empty[$0] == nil })
        #expect(empty.isEmpty)
        #expect(empty.occupiedCount == 0)
    }

    @Test func subscriptReturnsValuesAndNilForGaps() {
        let slots = MenuSlots<Int>([.up: 1, .downLeft: 2])
        #expect(slots[.up] == 1)
        #expect(slots[.downLeft] == 2)
        #expect(slots[.right] == nil)
        #expect(!slots.isEmpty)
        #expect(slots.occupiedCount == 2)
    }

    @Test func allEightDirectionsCanBeFilled() {
        let all = Dictionary(uniqueKeysWithValues: MenuDirection.allCases.map { ($0, $0.slotIndex) })
        let slots = MenuSlots<Int>(all)
        #expect(slots.occupiedCount == 8)
        for direction in MenuDirection.allCases {
            #expect(slots[direction] == direction.slotIndex)
        }
    }

    @Test func slotsAreEqualByContent() {
        #expect(MenuSlots<Int>([.up: 1]) == MenuSlots<Int>([.up: 1]))
        #expect(MenuSlots<Int>([.up: 1]) != MenuSlots<Int>([.down: 1]))
        #expect(MenuSlots<Int>([.up: 1]) != MenuSlots<Int>([.up: 2]))
    }

    @Test func setterWritesAndClearsASlot() {
        var slots = MenuSlots<Int>.empty
        slots[.right] = 5
        #expect(slots[.right] == 5)
        #expect(slots[.left] == nil)
        slots[.right] = nil
        #expect(slots[.right] == nil)
        #expect(slots.isEmpty)
    }

    @Test func occupiedCountFollowsTheSetter() {
        var slots = MenuSlots<Int>([.up: 1])
        slots[.down] = 2
        #expect(slots.occupiedCount == 2)
        slots[.up] = nil
        #expect(slots.occupiedCount == 1)
    }

    @Test func equalityHoldsAfterSetting() {
        var slots = MenuSlots<Int>.empty
        slots[.up] = 1
        #expect(slots == MenuSlots<Int>([.up: 1]))
    }
}
