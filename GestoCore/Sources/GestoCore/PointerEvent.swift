/// Mouse button of a platform pointer event.
public enum PointerButton: Sendable, Equatable, CaseIterable {
    /// Left button, or a one-finger click on a trackpad.
    case primary
    /// Right button, or a two-finger click on a trackpad.
    case secondary
    /// Any further button (middle, side buttons).
    case other
}

/// Platform-independent mouse event fed into `StrokeTracker`.
///
/// `point` uses the screen convention of `GesturePoint` (origin top-left, `y` down) and a
/// monotonic timestamp in seconds.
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

    public init(_ phase: Phase, button: PointerButton, at point: GesturePoint) {
        self.phase = phase
        self.button = button
        self.point = point
    }
}
