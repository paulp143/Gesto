/// A profile action that sends a freely defined shortcut (issue #11).
public struct CustomAction: Hashable, Sendable {
    /// Display title, non-empty and trimmed (the decoder guarantees this).
    public let title: String
    public let keys: KeyCombination

    public init(title: String, keys: KeyCombination) {
        self.title = title
        self.keys = keys
    }
}

/// What a gesture triggers: a built-in action or a profile-defined shortcut.
public enum BoundAction: Hashable, Sendable, CustomStringConvertible {
    case builtIn(GestureAction)
    case custom(CustomAction)

    /// Log text: "undo" or "custom(Reload Window)". Contains no coordinates.
    public var description: String {
        switch self {
        case .builtIn(let action): action.rawValue
        case .custom(let action): "custom(\(action.title))"
        }
    }
}
