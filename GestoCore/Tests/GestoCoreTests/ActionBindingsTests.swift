import Testing
@testable import GestoCore

@Suite("ActionBindings")
struct ActionBindingsTests {
    private var reload: CustomAction {
        CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!)
    }

    @Test func wrapsActionMapAsBuiltIn() throws {
        let bindings = ActionBindings(.globalDefaults)
        #expect(bindings.actions.count == ActionMap.globalDefaults.allReferences.count)
        for (gesture, action) in ActionMap.globalDefaults.bindings {
            #expect(bindings.action(for: gesture) == .builtIn(action))
        }
        for (gesture, system) in ActionMap.globalDefaults.systemBindings {
            #expect(bindings.action(for: gesture) == .system(system))
        }
        for (gesture, app) in ActionMap.globalDefaults.appBindings {
            #expect(bindings.action(for: gesture) == .activateApp(app))
        }
    }

    @Test func dropsEmptyGesture() {
        let bindings = ActionBindings([.empty: .builtIn(.undo), Gesture(.down): .builtIn(.redo)])
        #expect(bindings.actions.count == 1)
        #expect(bindings.action(for: .empty) == nil)
    }

    @Test func overlayReplacesOnlyTheOverlappingGesture() {
        let overlay = ActionBindings([Gesture(.up, .left): .builtIn(.closeWindow)])
        let merged = ActionBindings(.globalDefaults).overlaid(with: overlay)
        #expect(merged.action(for: Gesture(.up, .left)) == .builtIn(.closeWindow))
        #expect(merged.action(for: Gesture(.left)) == .builtIn(.back))
        #expect(merged.action(for: Gesture(.right)) == .builtIn(.forward))
        #expect(merged.action(for: Gesture(.up, .right)) == .builtIn(.redo))
        #expect(merged.action(for: Gesture(.down, .right)) == .builtIn(.closeWindow))
        #expect(merged.action(for: Gesture(.up, .down)) == .builtIn(.openSettings))
        #expect(merged.actions.count == ActionMap.globalDefaults.allReferences.count)
    }

    @Test func overlayAddsNewGestures() {
        let overlay = ActionBindings([Gesture(.up): .custom(reload)])
        let merged = ActionBindings(.globalDefaults).overlaid(with: overlay)
        #expect(merged.actions.count == ActionMap.globalDefaults.allReferences.count + 1)
        #expect(merged.action(for: Gesture(.up)) == .custom(reload))
    }

    @Test func emptyOverlayIsIdentity() {
        let global = ActionBindings(.globalDefaults)
        #expect(global.overlaid(with: ActionBindings()) == global)
    }

    @Test func anOverlayReplacesTheDefaultDownGesture() {
        let overlay = ActionBindings([Gesture(.down): .custom(reload)])
        let merged = ActionBindings(.globalDefaults).overlaid(with: overlay)
        #expect(merged.action(for: Gesture(.down)) == .custom(reload))
        #expect(merged.actions.count == ActionMap.globalDefaults.allReferences.count)
    }
}
