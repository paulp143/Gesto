/// Outcome of resolving a recognized gesture against the bindings and the user's switches.
public enum ActionResolution: Equatable, Sendable, CustomStringConvertible {
    /// No binding (unknown or empty gesture).
    case unbound
    /// Bound, but the user switched the action off (issue #53). Nothing is performed. Only
    /// built-in actions can be switched off; profile shortcuts are always enabled.
    case disabled(GestureAction)
    /// Bound and enabled: a built-in action or a profile shortcut.
    case enabled(BoundAction)
    /// The quit gesture with confirmation on (issue #77): nothing is performed until
    /// the associated confirmation gesture follows. Produced only by `GestureActionDispatcher`.
    case awaitingConfirmation(Gesture)
    /// A recognized stroke ended a pending quit confirmation without confirming. Nothing is
    /// performed. Produced only by `GestureActionDispatcher`.
    case confirmationCancelled

    /// The action to perform, `nil` for `.unbound`, `.disabled` and the pending quit states.
    public var actionToPerform: BoundAction? {
        switch self {
        case .enabled(let action): action
        case .unbound, .disabled, .awaitingConfirmation, .confirmationCancelled: nil
        }
    }

    /// `true` only for an enabled `openAppMenu`; the input source then opens the menu instead of dispatching.
    public var opensMenu: Bool { self == .enabled(.builtIn(.openAppMenu)) }

    /// `true` only for an enabled `searchMenu`; the input source then opens the search menu (issue #229).
    public var opensSearchMenu: Bool { self == .enabled(.builtIn(.searchMenu)) }

    /// `true` only for an enabled `appFunctionMenu`; the input source then opens the function menu (issue #318).
    public var opensFunctionMenu: Bool { self == .enabled(.builtIn(.appFunctionMenu)) }

    /// Log text: "none", "undo", "custom(Reload Window)", "closeWindow (disabled)". Contains no coordinates.
    public var description: String {
        switch self {
        case .unbound: "none"
        case .disabled(let action): "\(action.rawValue) (disabled)"
        case .enabled(let action): action.description
        case .awaitingConfirmation: "quitApp (awaiting confirmation)"
        case .confirmationCancelled: "confirmation cancelled"
        }
    }
}

/// Hot-path lookup from a gesture to the action to perform: one dictionary and one set lookup,
/// no allocation, no I/O. Mutated only when settings or the active profile change.
public struct ActionResolver: Sendable, Equatable {
    /// Gesture → action bindings. `ProfileSwitcher` replaces them when the active app changes.
    public var bindings: ActionBindings
    /// Actions that must not fire. Entries without a binding have no effect.
    public var disabledActions: Set<GestureAction>

    public init(bindings: ActionBindings, disabledActions: Set<GestureAction> = []) {
        self.bindings = bindings
        self.disabledActions = disabledActions
    }

    /// Global bindings only, all wrapped as `.builtIn`.
    public init(map: ActionMap, disabledActions: Set<GestureAction> = []) {
        self.init(bindings: ActionBindings(map), disabledActions: disabledActions)
    }

    public func resolve(_ gesture: Gesture) -> ActionResolution {
        guard let action = bindings.action(for: gesture) else { return .unbound }
        if case .builtIn(let builtIn) = action, disabledActions.contains(builtIn) {
            return .disabled(builtIn)
        }
        return .enabled(action)
    }
}
