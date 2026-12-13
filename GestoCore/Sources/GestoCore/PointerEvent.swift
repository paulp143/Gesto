/// Mouse button of a platform pointer event.
public enum PointerButton: Sendable, Equatable, CaseIterable {
    /// Left button, or a one-finger click on a trackpad.
    case primary
    /// Right button, or a two-finger click on a trackpad.
    case secondary
    /// Middle button (button number 2), issue #260.
    case middle
    /// Any further button (side buttons).
    case other
}

/// Modifier keys held during a pointer event (issue #260). A platform-independent subset of the
/// platform flags: only ⇧, ⌃, ⌥ and ⌘ are represented, everything else is dropped by the platform layer.
public struct PointerModifiers: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let shift = PointerModifiers(rawValue: 1 << 0)
    public static let control = PointerModifiers(rawValue: 1 << 1)
    public static let option = PointerModifiers(rawValue: 1 << 2)
    public static let command = PointerModifiers(rawValue: 1 << 3)
}

/// Platform-independent mouse event fed into `StrokeTracker`.
///
/// `point` uses the screen convention of `GesturePoint` (origin top-left, `y` down) and a
/// monotonic timestamp in seconds. `modifiers` is read only on a down of a modifier trigger
/// (see `GestureTrigger.matches(_:)`); every other event may leave it empty.
public struct PointerEvent: Sendable, Equatable {
    /// Stage of a button interaction.
    public enum Phase: Sendable, Equatable, CaseIterable {
        case down
        case dragged
        case up
    }

    public var phase: Phase
    public var button: PointerButton
    public var point: GesturePoint
    /// Modifier keys held at the time of the event.
    public var modifiers: PointerModifiers

    public init(_ phase: Phase, button: PointerButton, at point: GesturePoint, modifiers: PointerModifiers = []) {
        self.phase = phase
        self.button = button
        self.point = point
        self.modifiers = modifiers
    }
}
