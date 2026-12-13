/// Mouse button of a platform pointer event.
public enum PointerButton: Sendable, Hashable {
    /// Left button, or a one-finger click on a trackpad.
    case primary
    /// Right button, or a two-finger click on a trackpad.
    case secondary
    /// Middle button (button number 2), issue #260.
    case middle
    /// Side button with its platform-independent number (≥ 3): 3 = back / BTN_SIDE, 4 = forward / BTN_EXTRA, …
    case other(Int)

    /// Platform-independent number: 0 primary, 1 secondary, 2 middle, n for `.other(n)`.
    public var number: Int {
        switch self {
        case .primary: 0
        case .secondary: 1
        case .middle: 2
        case .other(let number): number
        }
    }

    /// `nil` for negative numbers; 0, 1 and 2 give the named cases; n ≥ 3 gives `.other(n)`.
    public init?(number: Int) {
        switch number {
        case ..<0: return nil
        case 0: self = .primary
        case 1: self = .secondary
        case 2: self = .middle
        default: self = .other(number)
        }
    }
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
