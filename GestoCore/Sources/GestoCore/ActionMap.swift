/// Lookup table from gestures to actions.
public struct ActionMap: Sendable, Equatable {
    /// Gesture → action bindings. Never contains `Gesture.empty`.
    public let bindings: [Gesture: GestureAction]

    /// Creates a map. A binding for `Gesture.empty` is dropped, because an empty gesture
    /// (click or jitter) must never trigger an action.
    public init(_ bindings: [Gesture: GestureAction] = [:]) {
        self.bindings = bindings.filter { !$0.key.isEmpty }
    }

    /// Returns the bound action, or `nil` for unknown or empty gestures. Never throws.
    public func action(for gesture: Gesture) -> GestureAction? {
        bindings[gesture]
    }

    /// Default global bindings of the first version.
    public static let globalDefaults = ActionMap([
        Gesture(.left): .back,
        Gesture(.right): .forward,
        Gesture(.up, .left): .undo,
        Gesture(.up, .right): .redo,
        Gesture(.down, .right): .closeWindow,
        Gesture(.up, .down): .openSettings,
        Gesture(.down): .openAppMenu,
        Gesture(.up, .down, .up, .left): .quitApp,
    ])
}
