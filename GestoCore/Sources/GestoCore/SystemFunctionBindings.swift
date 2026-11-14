extension ActionBindings {
    /// The global bindings: every default of `defaults` as `.builtIn`, plus each system
    /// function's gesture as `.system` (issue #25). Also used to fold legacy settings (issue #72).
    ///
    /// A system gesture never replaces a default: if a default already uses the gesture (for
    /// example because a later version added it), the system entry is dropped. If two system
    /// functions share a gesture, the first in `SystemFunction.allCases` order wins. Empty gestures
    /// are dropped. This keeps the result well defined even for hand-edited stored settings.
    public static func global(defaults: ActionMap, systemFunctions: [SystemFunction: Gesture]) -> ActionBindings {
        var actions = ActionBindings(defaults).actions
        for function in SystemFunction.allCases {
            guard let gesture = systemFunctions[function], !gesture.isEmpty, actions[gesture] == nil else { continue }
            actions[gesture] = .system(function)
        }
        return ActionBindings(actions)
    }
}
