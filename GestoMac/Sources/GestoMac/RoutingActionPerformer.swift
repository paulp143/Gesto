import GestoCore

/// The platform performer of the gesture dispatcher: system functions go to the
/// `SystemFunctionPerformer`, app activations and app-local actions (`openGestoSettings`) to their
/// handlers, and every other action (built-in or profile shortcut) to the keyboard shortcut
/// performer (issue #25, #78, #80).
@MainActor
final class RoutingActionPerformer: GestureActionPerformer {
    private let shortcuts: any GestureActionPerformer
    private let systemFunctions: any SystemFunctionPerformer
    private let activateApp: @MainActor (LauncherApp) -> Void
    private let openGestoSettings: @MainActor () -> Void

    init(
        shortcuts: any GestureActionPerformer,
        systemFunctions: any SystemFunctionPerformer,
        activateApp: @escaping @MainActor (LauncherApp) -> Void = { _ in },
        openGestoSettings: @escaping @MainActor () -> Void = {}
    ) {
        self.shortcuts = shortcuts
        self.systemFunctions = systemFunctions
        self.activateApp = activateApp
        self.openGestoSettings = openGestoSettings
    }

    func perform(_ action: BoundAction) {
        switch action {
        case .system(let function):
            systemFunctions.perform(function)
        case .activateApp(let app):
            Task { [activateApp] in activateApp(app) }
        case .builtIn(.openGestoSettings):
            Task { [openGestoSettings] in openGestoSettings() }
        case .builtIn, .custom:
            shortcuts.perform(action)
        }
    }
}
