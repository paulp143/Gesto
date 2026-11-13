import Testing
@testable import GestoCore

@Suite("Menu layout")
struct MenuLayoutTests {
    private func shortcut(_ title: String, key: Character = "c") throws -> MenuAction {
        .bound(.custom(CustomAction(title: title, keys: try #require(KeyCombination(key: key, modifiers: [.command])))))
    }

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

    @Test func emptyLayoutIsEmpty() {
        #expect(MenuLayout.empty.isEmpty)
        #expect(MenuLayout.empty.root.occupiedCount == 0)
    }

    @Test func layoutWithASlotIsNotEmpty() {
        let entry = MenuEntry(action: .system(.volumeUp), title: nil)
        let layout = MenuLayout(root: MenuSlots([.up: .entry(entry)]))
        #expect(!layout.isEmpty)
    }

    @Test func systemFunctionRawValuesAreStable() {
        #expect(SystemFunction.allCases.map(\.rawValue)
            == ["volumeUp", "volumeDown", "toggleMute", "brightnessUp", "brightnessDown", "missionControl"])
    }

    @Test func actionDescriptions() throws {
        #expect(MenuAction.bound(.builtIn(.undo)).description == "undo")
        #expect(try shortcut("Copy").description == "custom(Copy)")
        #expect(MenuAction.system(.volumeUp).description == "system(volumeUp)")
    }

    @Test func entryKeepsActionAndTitle() {
        let entry = MenuEntry(action: .system(.missionControl), title: "Mission Control")
        #expect(entry.action == .system(.missionControl))
        #expect(entry.title == "Mission Control")
        #expect(MenuEntry(action: .bound(.builtIn(.redo)), title: nil).title == nil)
    }

    @Test func submenuAndScreens() {
        let entries = MenuSlots([.up: MenuEntry(action: .system(.toggleMute), title: nil)])
        let submenu = MenuSubmenu(title: "System", entries: entries)
        #expect(submenu.title == "System")
        #expect(submenu.entries[.up]?.action == .system(.toggleMute))
        let root = MenuSlots<MenuSlot>([.left: .submenu(submenu)])
        #expect(MenuScreen.root(root) != MenuScreen.submenu(submenu))
        #expect(MenuScreen.submenu(submenu) == MenuScreen.submenu(submenu))
    }
}
