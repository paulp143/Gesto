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
}
