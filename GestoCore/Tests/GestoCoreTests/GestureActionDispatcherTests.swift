import Testing
@testable import GestoCore

/// Records performed actions instead of sending shortcuts.
@MainActor
private final class RecordingPerformer: GestureActionPerformer {
    private(set) var performed: [GestureAction] = []

    func perform(_ action: GestureAction) {
        performed.append(action)
    }
}

@Suite("GestureActionDispatcher")
@MainActor
struct GestureActionDispatcherTests {
    @Test func performsEnabledAction() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .enabled(.undo))
        #expect(performer.performed == [.undo])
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
        #expect(dispatcher.dispatch(Gesture(.down)) == .unbound)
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
        #expect(performer.performed == [.undo, .undo])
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
        #expect(dispatcher.dispatch(Gesture(.up)) == .enabled(.redo))
        #expect(performer.performed == [.redo])
    }

    @Test func applyCopiesSwitchesAndKeepsBindings() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.apply(GestoSettings(disabledActions: [.undo]))
        #expect(dispatcher.resolver.map == .globalDefaults)
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .disabled(.undo))
        dispatcher.apply(GestoSettings())
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .enabled(.undo))
        #expect(performer.performed == [.undo])
    }

    @Test func applyIgnoresThePauseFlag() {
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: RecordingPerformer())
        dispatcher.apply(GestoSettings(gesturesEnabled: false, disabledActions: [.redo]))
        #expect(dispatcher.resolver.disabledActions == [.redo])
    }
}
