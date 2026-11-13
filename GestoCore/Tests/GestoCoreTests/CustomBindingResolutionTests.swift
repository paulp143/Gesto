import Testing
@testable import GestoCore

@MainActor
private final class CustomRecordingPerformer: GestureActionPerformer {
    private(set) var performed: [BoundAction] = []

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

@MainActor
@Suite("Resolution of profile bindings")
struct CustomBindingResolutionTests {
    private let reload = CustomAction(
        title: "Reload Window",
        keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!
    )

    private var profileBindings: ActionBindings {
        ActionBindings(.globalDefaults).overlaid(with: ActionBindings([
            Gesture(.down): .builtIn(.undo),
            Gesture(.down, .up): .custom(reload),
        ]))
    }

    @Test func profileBuiltInRespectsSwitch() {
        let resolver = ActionResolver(bindings: profileBindings, disabledActions: [.undo])
        #expect(resolver.resolve(Gesture(.down)) == .disabled(.undo))
    }

    @Test func customActionIsNeverDisabled() {
        let resolver = ActionResolver(bindings: profileBindings, disabledActions: Set(GestureAction.allCases))
        #expect(resolver.resolve(Gesture(.down, .up)) == .enabled(.custom(reload)))
    }

    @Test func customDescription() {
        #expect(ActionResolution.enabled(.custom(reload)).description == "custom(Reload Window)")
    }

    @Test func dispatcherPassesCustomActionToPerformer() {
        let performer = CustomRecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(bindings: profileBindings), performer: performer)
        dispatcher.dispatch(Gesture(.down, .up))
        #expect(performer.performed == [.custom(reload)])
    }

    @Test func applyKeepsSwappedBindings() {
        let performer = CustomRecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(bindings: ActionBindings()), performer: performer)
        dispatcher.resolver.bindings = profileBindings
        dispatcher.apply(GestoSettings(disabledActions: [.redo]))
        #expect(dispatcher.resolver.bindings == profileBindings)
    }

    @Test func resolveWithOverlaidBindingsStaysFarBelowTheHotPathBudget() {
        let resolver = ActionResolver(bindings: profileBindings, disabledActions: [.closeWindow])
        let gestures = [Gesture(.up, .left), Gesture(.down, .up), Gesture(.down), Gesture(.left)]
        let iterations = 10_000
        var enabledCount = 0
        let elapsed = ContinuousClock().measure {
            for index in 0..<iterations where resolver.resolve(gestures[index % gestures.count]).actionToPerform != nil {
                enabledCount += 1
            }
        }
        #expect(enabledCount == iterations)
        #expect(elapsed / iterations < .microseconds(50))
    }
}
