/// Gesture → bound action lookup used on the gesture hot path. Global bindings plus, if a
/// profile is active, the profile's bindings overlaid at load time (issue #12).
public struct ActionBindings: Sendable, Equatable {
    /// Never contains `Gesture.empty`.
    public let actions: [Gesture: BoundAction]

    /// Drops a binding for `Gesture.empty`, like `ActionMap.init`.
    public init(_ actions: [Gesture: BoundAction] = [:]) {
        self.actions = actions.filter { !$0.key.isEmpty }
    }

    /// Wraps every binding of `map` as `.builtIn`.
    public init(_ map: ActionMap) {
        self.actions = map.bindings.mapValues { .builtIn($0) }
    }

    /// Bound action or `nil`. One dictionary lookup, never throws.
    public func action(for gesture: Gesture) -> BoundAction? {
        actions[gesture]
    }

    /// Copy without the bindings of `gestures`.
    public func removing(_ gestures: Set<Gesture>) -> ActionBindings {
        ActionBindings(actions.filter { !gestures.contains($0.key) })
    }

    /// Copy where every gesture of `overrides` replaces or adds its binding; all other bindings stay.
    public func overlaid(with overrides: ActionBindings) -> ActionBindings {
        ActionBindings(actions.merging(overrides.actions) { _, override in override })
    }
}
