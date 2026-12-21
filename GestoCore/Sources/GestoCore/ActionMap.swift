/// Lookup table from gestures to actions.
public struct ActionMap: Sendable, Equatable {
    /// Gesture → built-in action bindings. Never contains `Gesture.empty`.
    public let bindings: [Gesture: GestureAction]
    /// Gesture → system function bindings. Never contains `Gesture.empty` or keys in `bindings`.
    public let systemBindings: [Gesture: SystemFunction]
    /// Gesture → app activation defaults (issue #80). Never contains `Gesture.empty` or keys of
    /// `bindings` or `systemBindings`.
    public let appBindings: [Gesture: LauncherApp]

    /// Creates a map. Bindings for `Gesture.empty` are dropped, because an empty gesture
    /// (click or jitter) must never trigger an action. Precedence when a gesture appears in more
    /// than one map: `bindings` > `systemBindings` > `appBindings`.
    public init(
        _ bindings: [Gesture: GestureAction] = [:],
        systemBindings: [Gesture: SystemFunction] = [:],
        appBindings: [Gesture: LauncherApp] = [:]
    ) {
        let filteredBuiltIns = bindings.filter { !$0.key.isEmpty }
        let filteredSystem = systemBindings.filter { !$0.key.isEmpty && filteredBuiltIns[$0.key] == nil }
        self.bindings = filteredBuiltIns
        self.systemBindings = filteredSystem
        self.appBindings = appBindings.filter { !$0.key.isEmpty && filteredBuiltIns[$0.key] == nil && filteredSystem[$0.key] == nil }
    }

    /// Returns the bound built-in action, or `nil` for unknown or empty gestures. Never throws.
    public func action(for gesture: Gesture) -> GestureAction? {
        bindings[gesture]
    }

    /// Effective reference for `gesture` in this map, or `nil` if unbound.
    public func reference(for gesture: Gesture) -> ActionReference? {
        if let action = bindings[gesture] { return .builtIn(action) }
        if let system = systemBindings[gesture] { return .system(system) }
        if let app = appBindings[gesture] { return .activateApp(app) }
        return nil
    }

    /// Every gesture mapped to its `ActionReference` (built-ins, system functions, and app bindings).
    public var allReferences: [Gesture: ActionReference] {
        var result = appBindings.mapValues { ActionReference.activateApp($0) }
        for (gesture, system) in systemBindings {
            result[gesture] = .system(system)
        }
        for (gesture, action) in bindings {
            result[gesture] = .builtIn(action)
        }
        return result
    }

    /// Default global bindings (28 built-ins + 6 system functions + 1 app; ↑↓↑→ is `QuitConfirmation.defaultGesture`).
    public static let globalDefaults = ActionMap(
        [
            Gesture(.left): .back,
            Gesture(.right): .forward,
            Gesture(.up, .left): .undo,
            Gesture(.up, .right): .redo,
            Gesture(.down, .right): .searchMenu,
            Gesture(.down, .right, .down): .appFunctionMenu,
            Gesture(.left, .right): .closeTab,
            Gesture(.right, .left): .reopenTab,
            Gesture(.up, .down): .openSettings,
            Gesture(.down): .openAppMenu,
            Gesture(.up, .down, .up, .left): .quitApp,
            // Dateien und Ablage
            Gesture(.up, .down, .right): .newWindow,
            Gesture(.down, .left, .up): .save,
            Gesture(.up, .right, .down): .saveAs,
            Gesture(.down, .left): .newFolder,
            Gesture(.left, .up): .rename,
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
        ],
        appBindings: [
            Gesture(.left, .right, .up): .finder,
        ]
    )
}
