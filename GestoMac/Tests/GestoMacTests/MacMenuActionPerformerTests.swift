import GestoCore
import Testing

@MainActor
@Suite("MacMenuActionPerformer")
struct MacMenuActionPerformerTests {
    private func make() -> (MacMenuActionPerformer, RecordingShortcutPerformer, RecordingSystemFunctionPerformer) {
        let shortcuts = RecordingShortcutPerformer()
        let system = RecordingSystemFunctionPerformer()
        return (MacMenuActionPerformer(shortcuts: shortcuts, system: system), shortcuts, system)
    }

    @Test func builtInActionsGoToTheShortcutPerformer() {
        let (performer, shortcuts, system) = make()
        performer.perform(.bound(.builtIn(.undo)))
        #expect(shortcuts.performed == [.builtIn(.undo)])
        #expect(system.performed.isEmpty)
    }

    @Test func customShortcutsGoToTheShortcutPerformer() throws {
        let (performer, shortcuts, system) = make()
        let custom = CustomAction(title: "Copy", keys: try #require(KeyCombination(key: "c", modifiers: [.command])))
        performer.perform(.bound(.custom(custom)))
        #expect(shortcuts.performed == [.custom(custom)])
        #expect(system.performed.isEmpty)
    }

    @Test(arguments: SystemFunction.allCases)
    func systemFunctionsGoToTheSystemPerformer(function: SystemFunction) {
        let (performer, shortcuts, system) = make()
        performer.perform(.system(function))
        #expect(system.performed == [function])
        #expect(shortcuts.performed.isEmpty)
    }
}
