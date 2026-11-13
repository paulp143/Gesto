import GestoCore

/// One cell of the menu panel. An empty slot has no text.
struct MenuPanelCell: Equatable, Sendable {
    /// "↑ File ›" (arrow, title, marker for submenus); `""` for a gap.
    let text: String
    let isSubmenu: Bool
    let isEmpty: Bool
}

/// Everything the panel shows for one page.
struct MenuPanelContent: Equatable, Sendable {
    /// Title in the middle of the panel: the app name on the root page, the group name in a submenu.
    let centerTitle: String
    /// Always eight cells in slot order (`MenuDirection.slotIndex`).
    let cells: [MenuPanelCell]
}

/// Texts of the app menu (German UI language). Pure, so it is unit-tested without windows.
enum MenuPresentation {
    static let rootTitle = "Gesto"
    /// Marks a slot that opens a submenu.
    static let submenuMarker = " ›"

    /// German name of a system function, shown when the menu file gives no title.
    static func name(for function: SystemFunction) -> String {
        switch function {
        case .volumeUp: "Lauter"
        case .volumeDown: "Leiser"
        case .toggleMute: "Ton aus/an"
        case .brightnessUp: "Heller"
        case .brightnessDown: "Dunkler"
        case .missionControl: "Mission Control"
        }
    }

    /// The title from the menu file, else the German name of the action.
    static func title(for entry: MenuEntry) -> String {
        if let title = entry.title { return title }
        switch entry.action {
        case .bound(let action): return ActionPresentation.title(for: action)
        case .system(let function): return name(for: function)
        }
    }

    static func content(for screen: MenuScreen) -> MenuPanelContent {
        switch screen {
        case .root(let slots):
            return MenuPanelContent(
                centerTitle: rootTitle,
                cells: MenuDirection.allCases.map { cell(for: slots[$0], direction: $0) }
            )
        case .submenu(let submenu):
            return MenuPanelContent(
                centerTitle: submenu.title,
                cells: MenuDirection.allCases.map { cell(for: submenu.entries[$0].map(MenuSlot.entry), direction: $0) }
            )
        }
    }

    private static func cell(for slot: MenuSlot?, direction: MenuDirection) -> MenuPanelCell {
        switch slot {
        case nil:
            MenuPanelCell(text: "", isSubmenu: false, isEmpty: true)
        case .entry(let entry)?:
            MenuPanelCell(text: "\(direction.symbol) \(title(for: entry))", isSubmenu: false, isEmpty: false)
        case .submenu(let submenu)?:
            MenuPanelCell(text: "\(direction.symbol) \(submenu.title)\(submenuMarker)", isSubmenu: true, isEmpty: false)
        }
    }
}
