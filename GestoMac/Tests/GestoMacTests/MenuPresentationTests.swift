import GestoCore
import Testing

@Suite("Menu presentation")
struct MenuPresentationTests {
    @Test(arguments: [
        (SystemFunction.volumeUp, "Lauter"),
        (.volumeDown, "Leiser"),
        (.toggleMute, "Ton aus/an"),
        (.brightnessUp, "Heller"),
        (.brightnessDown, "Dunkler"),
        (.missionControl, "Mission Control"),
    ] as [(SystemFunction, String)])
    func germanSystemNames(function: SystemFunction, name: String) {
        #expect(MenuPresentation.name(for: function) == name)
    }

    @Test func entryTitleFallbackOrder() throws {
        let custom = CustomAction(title: "Copy", keys: try #require(KeyCombination(key: "c", modifiers: [.command])))
        // The file's title wins.
        #expect(MenuPresentation.title(for: MenuEntry(action: .bound(.builtIn(.undo)), title: "Take back")) == "Take back")
        // A named action without title shows its German name.
        #expect(MenuPresentation.title(for: MenuEntry(action: .bound(.builtIn(.undo)), title: nil)) == "Rückgängig")
        // A system function without title shows its German name.
        #expect(MenuPresentation.title(for: MenuEntry(action: .system(.volumeUp), title: nil)) == "Lauter")
        // A custom action without a menu title falls back to the action's own title.
        #expect(MenuPresentation.title(for: MenuEntry(action: .bound(.custom(custom)), title: nil)) == "Copy")
    }

    private var subLayout: MenuSlots<MenuSlot> {
        let submenu = MenuSubmenu(title: "Edit", entries: MenuSlots([.up: MenuEntry(action: .system(.toggleMute), title: nil)]))
        return MenuSlots([
            .up: .submenu(submenu),
            .right: .entry(MenuEntry(action: .bound(.builtIn(.redo)), title: "Redo")),
        ])
    }

    @Test func rootContentHasEightCellsInSlotOrder() {
        let content = MenuPresentation.content(for: .root(subLayout))
        #expect(content.centerTitle == "Gesto")
        #expect(content.cells.count == 8)
        #expect(content.cells[MenuDirection.up.slotIndex] == MenuPanelCell(text: "↑ Edit ›", isSubmenu: true, isEmpty: false))
        #expect(content.cells[MenuDirection.right.slotIndex] == MenuPanelCell(text: "→ Redo", isSubmenu: false, isEmpty: false))
    }

    @Test func gapsAreEmptyCellsWithoutText() {
        let content = MenuPresentation.content(for: .root(subLayout))
        let cell = content.cells[MenuDirection.downLeft.slotIndex]
        #expect(cell == MenuPanelCell(text: "", isSubmenu: false, isEmpty: true))
    }

    @Test func submenuContentUsesTheSubmenuTitleAndEntryNames() {
        guard case .submenu(let submenu)? = subLayout[.up] else {
            Issue.record("up must be a submenu")
            return
        }
        let content = MenuPresentation.content(for: .submenu(submenu))
        #expect(content.centerTitle == "Edit")
        #expect(content.cells[MenuDirection.up.slotIndex] == MenuPanelCell(text: "↑ Ton aus/an", isSubmenu: false, isEmpty: false))
        #expect(content.cells.filter { !$0.isEmpty }.count == 1)
    }

    @Test func emptySlotsGiveAllEmptyCells() {
        let content = MenuPresentation.content(for: .root(.empty))
        #expect(content.cells.count == 8)
        #expect(content.cells.allSatisfy { $0.isEmpty })
    }
}
