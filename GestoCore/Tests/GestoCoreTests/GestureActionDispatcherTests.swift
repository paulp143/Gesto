import Testing
@testable import GestoCore

/// Records performed actions instead of sending shortcuts.
@MainActor
private final class RecordingPerformer: GestureActionPerformer {
    private(set) var performed: [BoundAction] = []

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

@Suite("GestureActionDispatcher")
@MainActor
struct GestureActionDispatcherTests {
    @Test func performsEnabledAction() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .enabled(.builtIn(.undo)))
        #expect(performer.performed == [.builtIn(.undo)])
    }

    @Test func disabledActionPerformsNothing() {
        let performer = RecordingPerformer()
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.closeWindow])
        let dispatcher = GestureActionDispatcher(resolver: resolver, performer: performer)
        #expect(dispatcher.dispatch(Gesture(.down, .right)) == .disabled(.closeWindow))
        #expect(performer.performed.isEmpty)
    }

    @Test func unknownGesturePerformsNothing() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.up)) == .unbound)
        #expect(performer.performed.isEmpty)
    }

    @Test func resolverUpdateAppliesToNextGesture() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.dispatch(Gesture(.up, .left))
        dispatcher.resolver.disabledActions = [.undo]
        dispatcher.dispatch(Gesture(.up, .left))
        dispatcher.resolver.disabledActions = []
        dispatcher.dispatch(Gesture(.up, .left))
        #expect(performer.performed == [.builtIn(.undo), .builtIn(.undo)])
    }

    @Test("a disabled action never reaches the performer", arguments: GestureAction.allCases)
    func disabledActionNeverReachesPerformer(_ action: GestureAction) {
        let performer = RecordingPerformer()
        let map = ActionMap.globalDefaults
        let dispatcher = GestureActionDispatcher(
            resolver: ActionResolver(map: map, disabledActions: [action]),
            performer: performer
        )
        for (gesture, bound) in map.bindings where bound == action {
            #expect(dispatcher.dispatch(gesture) == .disabled(action))
        }
        #expect(performer.performed.isEmpty)
    }

    @Test func swappingTheWholeResolverAppliesToNextGesture() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.resolver = ActionResolver(map: ActionMap([Gesture(.up): .redo]))
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .unbound)
        #expect(dispatcher.dispatch(Gesture(.up)) == .enabled(.builtIn(.redo)))
        #expect(performer.performed == [.builtIn(.redo)])
    }

    @Test func applyCopiesSwitchesAndKeepsBindings() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.apply(GestoSettings(disabledActions: [.undo]))
        #expect(dispatcher.resolver.bindings == ActionBindings(.globalDefaults))
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .disabled(.undo))
        dispatcher.apply(GestoSettings())
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .enabled(.builtIn(.undo)))
        #expect(performer.performed == [.builtIn(.undo)])
    }

    @Test func applyIgnoresThePauseFlag() {
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: RecordingPerformer())
        dispatcher.apply(GestoSettings(gesturesEnabled: false, disabledActions: [.redo]))
        #expect(dispatcher.resolver.disabledActions == [.redo])
    }

    @Test func openAppMenuIsResolvedButNeverPerformed() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.down)) == .enabled(.builtIn(.openAppMenu)))
        #expect(performer.performed.isEmpty)
    }

    @Test func aSystemFunctionReachesThePerformerEvenWithEveryActionSwitchedOff() {
        let performer = RecordingPerformer()
        let bindings = ActionBindings([Gesture(.up): .system(.volumeUp)])
        let resolver = ActionResolver(bindings: bindings, disabledActions: Set(GestureAction.allCases))
        let dispatcher = GestureActionDispatcher(resolver: resolver, performer: performer)
        #expect(dispatcher.dispatch(Gesture(.up)) == .enabled(.system(.volumeUp)))
        #expect(performer.performed == [.system(.volumeUp)])
    }

    @Test func aSystemFunctionDescriptionNamesTheFunction() {
        #expect(BoundAction.system(.volumeUp).description == "system(volumeUp)")
        #expect(ActionResolution.enabled(.system(.missionControl)).description == "system(missionControl)")
    }
}
