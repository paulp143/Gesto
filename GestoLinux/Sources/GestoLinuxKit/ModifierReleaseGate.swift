import GestoCore

/// Holds the action of a modifier trigger until its modifiers are released (issue #282). X merges a still-held
/// physical modifier with the shortcut the action sends, so the action waits for the release. Pure state; the
/// caller reads the held modifiers and runs the action when `begin` or `modifiersChanged` says so.
public struct ModifierReleaseGate: Sendable {
    public enum Step: Sendable, Equatable {
        case runNow
        case wait
    }

    /// The trigger's modifiers, while an action waits for them to go up.
    private var required: PointerModifiers = []
    public private(set) var isWaiting = false

    public init() {}

    /// Decides whether the action may run now. `held` is `nil` when the modifiers cannot be read; then it runs now.
    public mutating func begin(required: PointerModifiers, held: PointerModifiers?) -> Step {
        guard let held, !held.isDisjoint(with: required) else {
            isWaiting = false
            return .runNow
        }
        self.required = required
        isWaiting = true
        return .wait
    }

    /// Feeds the held modifiers after a change. Returns `true` once the trigger's modifiers are all up, or the state
    /// cannot be read; the waiting action then runs now.
    public mutating func modifiersChanged(held: PointerModifiers?) -> Bool {
        guard isWaiting else { return false }
        guard let held, !held.isDisjoint(with: required) else {
            isWaiting = false
            return true
        }
        return false
    }

    /// Ends the wait without a release, for example when a new trigger press runs the pending action. Returns `true`
    /// if an action was waiting.
    public mutating func flush() -> Bool {
        let wasWaiting = isWaiting
        isWaiting = false
        return wasWaiting
    }
}
