import GestoCore

/// Runs the action of a selected menu entry: shortcuts through the shortcut performer, system
/// functions through the system performer.
@MainActor
final class MacMenuActionPerformer: MenuActionPerformer {
    private let shortcuts: any GestureActionPerformer
    private let system: any SystemFunctionPerformer

    init(shortcuts: any GestureActionPerformer, system: any SystemFunctionPerformer) {
        self.shortcuts = shortcuts
        self.system = system
    }

    func perform(_ action: MenuAction) {
        switch action {
        case .bound(let bound): shortcuts.perform(bound)
        case .system(let function): system.perform(function)
        }
    }
}
