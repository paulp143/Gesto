/// Exactly eight slots indexed by `MenuDirection.slotIndex`. A `nil` slot is a gap.
public struct MenuSlots<Element: Sendable & Equatable>: Sendable, Equatable {
    /// Always has exactly eight elements, in slot order.
    private let storage: [Element?]

    /// All slots empty.
    public static var empty: MenuSlots<Element> { MenuSlots([:]) }

    public init(_ elements: [MenuDirection: Element]) {
        var storage = [Element?](repeating: nil, count: MenuDirection.allCases.count)
        for (direction, element) in elements {
            storage[direction.slotIndex] = element
        }
        self.storage = storage
    }

    /// Element of `direction`, `nil` for a gap. O(1).
    public subscript(direction: MenuDirection) -> Element? {
        storage[direction.slotIndex]
    }

    public var isEmpty: Bool { occupiedCount == 0 }

    public var occupiedCount: Int { storage.reduce(0) { $0 + ($1 == nil ? 0 : 1) } }
}

/// A submenu: a title and up to eight entries. One nesting level only, so a submenu holds no submenus.
public struct MenuSubmenu: Sendable, Equatable {
    public let title: String
    /// Never empty (the decoder rejects empty submenus).
    public let entries: MenuSlots<MenuEntry>

    public init(title: String, entries: MenuSlots<MenuEntry>) {
        self.title = title
        self.entries = entries
    }
}

/// One occupied slot of the root page.
public enum MenuSlot: Sendable, Equatable {
    case entry(MenuEntry)
    case submenu(MenuSubmenu)
}

/// The decoded menu: eight root slots, gaps allowed.
public struct MenuLayout: Sendable, Equatable {
    public static let empty = MenuLayout(root: .empty)

    public let root: MenuSlots<MenuSlot>

    public init(root: MenuSlots<MenuSlot>) {
        self.root = root
    }

    public var isEmpty: Bool { root.isEmpty }
}

/// What the panel shows.
public enum MenuScreen: Sendable, Equatable {
    case root(MenuSlots<MenuSlot>)
    case submenu(MenuSubmenu)
}
