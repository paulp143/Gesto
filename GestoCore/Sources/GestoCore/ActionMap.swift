/// Lookup table from gestures to actions.
public struct ActionMap: Sendable, Equatable {
    /// Gesture → built-in action bindings. Never contains `Gesture.empty`.
    public let bindings: [Gesture: GestureAction]
    /// Gesture → system function bindings. Never contains `Gesture.empty` or keys in `bindings`.
    public let systemBindings: [Gesture: SystemFunction]

    /// Creates a map. Bindings for `Gesture.empty` are dropped, because an empty gesture
    /// (click or jitter) must never trigger an action. Built-in `bindings` take precedence
    /// over `systemBindings` if a gesture appears in both.
    public init(_ bindings: [Gesture: GestureAction] = [:], systemBindings: [Gesture: SystemFunction] = [:]) {
        let filteredBuiltIns = bindings.filter { !$0.key.isEmpty }
        self.bindings = filteredBuiltIns
        self.systemBindings = systemBindings.filter { !$0.key.isEmpty && filteredBuiltIns[$0.key] == nil }
    }

    /// Returns the bound built-in action, or `nil` for unknown or empty gestures. Never throws.
    public func action(for gesture: Gesture) -> GestureAction? {
        bindings[gesture]
    }

    /// Effective reference for `gesture` in this map, or `nil` if unbound.
    public func reference(for gesture: Gesture) -> ActionReference? {
        if let action = bindings[gesture] { return .builtIn(action) }
        if let system = systemBindings[gesture] { return .system(system) }
        return nil
    }

    /// Every gesture mapped to its `ActionReference` (built-ins and system functions).
    public var allReferences: [Gesture: ActionReference] {
        var result = systemBindings.mapValues { ActionReference.system($0) }
        for (gesture, action) in bindings {
            result[gesture] = .builtIn(action)
        }
        return result
    }

    /// Default global bindings (issue #78: extended with 25 global defaults; ↑↓↑→ is `QuitConfirmation.defaultGesture`).
    public static let globalDefaults = ActionMap(
        [
            Gesture(.left): .back,
            Gesture(.right): .forward,
            Gesture(.up, .left): .undo,
            Gesture(.up, .right): .redo,
            Gesture(.down, .right): .closeWindow,
            Gesture(.up, .down): .openSettings,
            Gesture(.down): .openAppMenu,
            Gesture(.up, .down, .up, .left): .quitApp,
            // Dateien und Ablage
            Gesture(.up, .down, .right): .newWindow,
            Gesture(.down, .left, .up): .save,
            Gesture(.up, .right, .down): .saveAs,
            Gesture(.down, .left): .newFolder,
            Gesture(.left, .up): .rename,
            Gesture(.left, .right, .up): .openFinder,
            // Bearbeiten
            Gesture(.down, .left, .right): .selectAll,
            Gesture(.left, .up, .down): .copy,
            Gesture(.up, .right, .up): .paste,
            Gesture(.right, .up, .left): .cut,
            Gesture(.left, .up, .right): .italic,
            // Ansicht und Fenster
            Gesture(.left, .right, .down): .toggleSidebar,
            Gesture(.right, .left, .up): .openHelp,
            // Suche und Apps
            Gesture(.right, .left, .down): .spotlight,
            Gesture(.down, .up, .down): .find,
            Gesture(.up, .right, .left): .switchApp,
            // Medien und System
            Gesture(.down, .up): .screenshot,
            // Gesto
            Gesture(.right, .down, .left, .up): .openGestoSettings,
        ],
        systemBindings: [
            Gesture(.left, .down, .up): .playPause,
            Gesture(.up, .right, .down, .left): .volumeUp,
            Gesture(.down, .left, .up, .right): .volumeDown,
            Gesture(.right, .left, .up, .down): .toggleMute,
            Gesture(.left, .up, .right, .down): .brightnessUp,
            Gesture(.down, .right, .left, .up): .brightnessDown,
        ]
    )
}
