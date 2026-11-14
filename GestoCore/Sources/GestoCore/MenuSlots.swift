/// Exactly eight slots indexed by `MenuDirection.slotIndex`. A `nil` slot is a gap.
public struct MenuSlots<Element: Sendable & Equatable>: Sendable, Equatable {
    /// Always has exactly eight elements, in slot order.
    private var storage: [Element?]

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
        get { storage[direction.slotIndex] }
        set { storage[direction.slotIndex] = newValue }
    }

    public var isEmpty: Bool { occupiedCount == 0 }

    public var occupiedCount: Int { storage.reduce(0) { $0 + ($1 == nil ? 0 : 1) } }
}
