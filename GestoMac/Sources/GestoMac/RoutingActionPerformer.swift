import GestoCore

/// The platform performer of the gesture dispatcher: system functions go to the
/// `SystemFunctionPerformer`, every other action (built-in or profile shortcut) to the keyboard
/// shortcut performer (issue #25).
@MainActor
final class RoutingActionPerformer: GestureActionPerformer {
    private let shortcuts: any GestureActionPerformer
    private let systemFunctions: any SystemFunctionPerformer

    init(shortcuts: any GestureActionPerformer, systemFunctions: any SystemFunctionPerformer) {
        self.shortcuts = shortcuts
        self.systemFunctions = systemFunctions
    }

    func perform(_ action: BoundAction) {
        switch action {
        case .system(let function):
            systemFunctions.perform(function)
        case .builtIn, .custom:
            shortcuts.perform(action)
        }
    }
}
