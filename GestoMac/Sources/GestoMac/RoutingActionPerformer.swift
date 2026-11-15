import GestoCore

/// The platform performer of the gesture dispatcher: system functions go to the
/// `SystemFunctionPerformer`, app-local actions (`openFinder`, `openGestoSettings`) to their
/// handlers, and every other action (built-in or profile shortcut) to the keyboard shortcut
/// performer (issue #25, #78).
@MainActor
final class RoutingActionPerformer: GestureActionPerformer {
    private let shortcuts: any GestureActionPerformer
    private let systemFunctions: any SystemFunctionPerformer
    private let openFinder: @MainActor () -> Void
    private let openGestoSettings: @MainActor () -> Void

    init(
        shortcuts: any GestureActionPerformer,
        systemFunctions: any SystemFunctionPerformer,
        openFinder: @escaping @MainActor () -> Void = {},
        openGestoSettings: @escaping @MainActor () -> Void = {}
    ) {
        self.shortcuts = shortcuts
        self.systemFunctions = systemFunctions
        self.openFinder = openFinder
        self.openGestoSettings = openGestoSettings
    }

    func perform(_ action: BoundAction) {
        switch action {
        case .system(let function):
            systemFunctions.perform(function)
        case .builtIn(.openFinder):
            Task { [openFinder] in openFinder() }
        case .builtIn(.openGestoSettings):
            Task { [openGestoSettings] in openGestoSettings() }
        case .builtIn, .custom:
            shortcuts.perform(action)
        }
    }
}
