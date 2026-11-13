/// Outcome of resolving a recognized gesture against the bindings and the user's switches.
public enum ActionResolution: Equatable, Sendable, CustomStringConvertible {
    /// No binding (unknown or empty gesture).
    case unbound
    /// Bound, but the user switched the action off (issue #53). Nothing is performed.
    case disabled(GestureAction)
    /// Bound and enabled.
    case enabled(GestureAction)

    /// The action to perform, `nil` for `.unbound` and `.disabled`.
    public var actionToPerform: GestureAction? {
        switch self {
        case .enabled(let action): action
        case .unbound, .disabled: nil
        }
    }

    /// Log text: "none", "undo", "closeWindow (disabled)". Contains no coordinates.
    public var description: String {
        switch self {
        case .unbound: "none"
        case .disabled(let action): "\(action.rawValue) (disabled)"
        case .enabled(let action): action.rawValue
        }
    }
}

/// Hot-path lookup from a gesture to the action to perform: one dictionary and one set lookup,
/// no allocation, no I/O. Mutated only when settings change.
public struct ActionResolver: Sendable, Equatable {
    /// Gesture → action bindings.
    public let map: ActionMap
    /// Actions that must not fire. Entries without a binding have no effect.
    public var disabledActions: Set<GestureAction>

    public init(map: ActionMap, disabledActions: Set<GestureAction> = []) {
        self.map = map
        self.disabledActions = disabledActions
    }

    public func resolve(_ gesture: Gesture) -> ActionResolution {
        guard let action = map.action(for: gesture) else { return .unbound }
        return disabledActions.contains(action) ? .disabled(action) : .enabled(action)
    }
}
