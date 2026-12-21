import Testing
@testable import GestoCore

@Suite("ActionResolver")
struct ActionResolverTests {
    @Test func enabledBindingResolves() {
        let resolution = ActionResolver(map: .globalDefaults).resolve(Gesture(.up, .left))
        #expect(resolution == .enabled(.builtIn(.undo)))
        #expect(resolution.actionToPerform == .builtIn(.undo))
    }

    @Test func enabledSearchMenuOpensTheMenuAndDoesNotPerform() {
        let resolution = ActionResolver(map: .globalDefaults).resolve(Gesture(.down, .right))
        #expect(resolution == .enabled(.builtIn(.searchMenu)))
        #expect(resolution.opensSearchMenu)
        #expect(!resolution.opensMenu)
    }

    @Test func opensFunctionMenuOnlyWhenEnabled() {
        let map = ActionMap([Gesture(.down, .right, .down): .appFunctionMenu])
        let enabled = ActionResolver(map: map).resolve(Gesture(.down, .right, .down))
        #expect(enabled == .enabled(.builtIn(.appFunctionMenu)))
        #expect(enabled.opensFunctionMenu)
        #expect(!enabled.opensSearchMenu)
        let disabled = ActionResolver(map: map, disabledActions: [.appFunctionMenu]).resolve(Gesture(.down, .right, .down))
        #expect(disabled == .disabled(.appFunctionMenu))
        #expect(!disabled.opensFunctionMenu)
    }

    @Test func disabledActionResolvesToDisabled() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.searchMenu])
        let resolution = resolver.resolve(Gesture(.down, .right))
        #expect(resolution == .disabled(.searchMenu))
        #expect(resolution.actionToPerform == nil)
    }

    @Test func disablingOneActionKeepsOthers() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.searchMenu])
        for (gesture, action) in ActionMap.globalDefaults.bindings where action != .searchMenu {
            #expect(resolver.resolve(gesture) == .enabled(.builtIn(action)))
        }
    }

    @Test func unknownGestureIsUnbound() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: Set(GestureAction.allCases))
        #expect(resolver.resolve(Gesture(.up)) == .unbound)
        #expect(resolver.resolve(Gesture(.right, .left, .right)) == .unbound)
    }

    @Test func emptyGestureIsUnbound() {
        #expect(ActionResolver(map: .globalDefaults).resolve(.empty) == .unbound)
    }

    @Test func disabledActionWithoutBindingHasNoEffect() {
        let resolver = ActionResolver(map: ActionMap([Gesture(.down): .undo]), disabledActions: [.redo])
        #expect(resolver.resolve(Gesture(.down)) == .enabled(.builtIn(.undo)))
    }

    @Test func allGesturesOfADisabledActionAreDisabled() {
        let map = ActionMap([Gesture(.down): .undo, Gesture(.left, .down): .undo])
        let resolver = ActionResolver(map: map, disabledActions: [.undo])
        #expect(resolver.resolve(Gesture(.down)) == .disabled(.undo))
        #expect(resolver.resolve(Gesture(.left, .down)) == .disabled(.undo))
    }

    @Test func reEnablingApplies() {
        var resolver = ActionResolver(map: .globalDefaults, disabledActions: [.undo])
        resolver.disabledActions.remove(.undo)
        #expect(resolver.resolve(Gesture(.up, .left)) == .enabled(.builtIn(.undo)))
    }

    @Test func descriptions() {
        #expect(ActionResolution.unbound.description == "none")
        #expect(ActionResolution.enabled(.builtIn(.undo)).description == "undo")
        #expect(ActionResolution.disabled(.closeWindow).description == "closeWindow (disabled)")
    }

    @Test func resolveStaysFarBelowTheHotPathBudget() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.searchMenu])
        let gestures = [Gesture(.up, .left), Gesture(.down, .right), Gesture(.up), Gesture(.left)]
        let iterations = 10_000
        var enabledCount = 0
        let elapsed = ContinuousClock().measure {
            for index in 0..<iterations where resolver.resolve(gestures[index % gestures.count]).actionToPerform != nil {
                enabledCount += 1
            }
        }
        #expect(enabledCount == iterations / 2)
        #expect(elapsed / iterations < .microseconds(50))
    }

    @Test func disablingForwardKeepsBack() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.forward])
        #expect(resolver.resolve(Gesture(.right)) == .disabled(.forward))
        #expect(resolver.resolve(Gesture(.left)) == .enabled(.builtIn(.back)))
    }

    @Test func opensMenuOnlyForAnEnabledOpenAppMenu() {
        let enabled = ActionResolver(map: .globalDefaults)
        #expect(enabled.resolve(Gesture(.down)).opensMenu)
        let disabled = ActionResolver(map: .globalDefaults, disabledActions: [.openAppMenu])
        #expect(disabled.resolve(Gesture(.down)) == .disabled(.openAppMenu))
        #expect(!disabled.resolve(Gesture(.down)).opensMenu)
        #expect(!enabled.resolve(Gesture(.up)).opensMenu)
        #expect(!enabled.resolve(Gesture(.up, .left)).opensMenu)
    }

    // MARK: - The app menu gesture (↓)

    private var reload: CustomAction {
        CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!)
    }

    @Test func downOpensTheMenuByDefault() {
        let resolver = ActionResolver(map: .globalDefaults)
        #expect(resolver.resolve(Gesture(.down)).opensMenu)
    }

    @Test func aProfileBindingOfDownReplacesTheMenu() {
        let bindings = ActionBindings(.globalDefaults).overlaid(with: ActionBindings([Gesture(.down): .custom(reload)]))
        let resolution = ActionResolver(bindings: bindings).resolve(Gesture(.down))
        #expect(resolution == .enabled(.custom(reload)))
        #expect(!resolution.opensMenu)
        #expect(resolution.actionToPerform == .custom(reload))
    }

    @Test func aProfileBindingOfDownBeatsASwitchedOffMenu() {
        let bindings = ActionBindings(.globalDefaults).overlaid(with: ActionBindings([Gesture(.down): .custom(reload)]))
        let resolver = ActionResolver(bindings: bindings, disabledActions: [.openAppMenu])
        #expect(resolver.resolve(Gesture(.down)) == .enabled(.custom(reload)))
        #expect(!resolver.resolve(Gesture(.down)).opensMenu)
    }

    @Test func switchingTheMenuOffStopsItFromOpening() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.openAppMenu])
        let resolution = resolver.resolve(Gesture(.down))
        #expect(resolution == .disabled(.openAppMenu))
        #expect(!resolution.opensMenu)
        #expect(resolution.actionToPerform == nil)
    }

    @Test func aBindingOfOtherGesturesToTheMenuActionOnlyOpensItWhenEnabled() {
        let bindings = ActionBindings([Gesture(.up): .builtIn(.openAppMenu)])
        #expect(ActionResolver(bindings: bindings).resolve(Gesture(.up)).opensMenu)
        #expect(!ActionResolver(bindings: bindings, disabledActions: [.openAppMenu]).resolve(Gesture(.up)).opensMenu)
    }

    @Test func resolvesActivateAppEvenWithDisabledActions() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: Set(GestureAction.allCases))
        #expect(resolver.resolve(Gesture(.left, .right, .up)) == .enabled(.activateApp(.finder)))
    }
}
