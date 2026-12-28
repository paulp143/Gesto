/// The trigger and the optional second one, both active at the same time (issue #376). The only place that turns
/// a second trigger off when it equals the first.
public struct GestureTriggers: Sendable, Hashable {
    public let first: GestureTrigger
    /// `nil` when off. Never the same input as `first`.
    public let second: GestureTrigger?

    public init(_ first: GestureTrigger, second: GestureTrigger? = nil) {
        self.first = first
        if let second, !second.hasSameInput(as: first) {
            self.second = second
        } else {
            self.second = nil
        }
    }
}

extension GestureTrigger {
    /// `true` if both need the same button, key code or modifiers. Ignores the key label, which is only displayed.
    public func hasSameInput(as other: GestureTrigger) -> Bool {
        guard modifiers == other.modifiers else { return false }
        switch (input, other.input) {
        case (.button(let mine), .button(let theirs)): return mine == theirs
        case (.key(let mine), .key(let theirs)): return mine.code == theirs.code
        case (.modifiers, .modifiers): return true
        default: return false
        }
    }
}
