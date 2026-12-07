import Testing
@testable import GestoCore

/// Performer double for the usage hook: records every performed action.
@MainActor
private final class UsagePerformer: GestureActionPerformer {
    private(set) var performed: [BoundAction] = []

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

@Suite("GestureActionDispatcher usage hook")
@MainActor
struct GestureActionDispatcherUsageTests {
    private static let quit = Gesture(.up, .down, .up, .left)
    private static let quitConfirmation = Gesture(.up, .down, .up, .right)

    /// A dispatcher with the default bindings and a list that collects every `onPerform` call.
    private static func makeDispatcher(
        settings: GestoSettings = .default
    ) -> (GestureActionDispatcher, UsagePerformer, () -> [(Gesture, BoundAction)]) {
        let performer = UsagePerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.apply(settings)
        var reported: [(Gesture, BoundAction)] = []
        dispatcher.onPerform = { gesture, action in reported.append((gesture, action)) }
        return (dispatcher, performer, { reported })
    }

    @Test func enabledActionIsReportedOnce() {
        let (dispatcher, _, reported) = Self.makeDispatcher()
        dispatcher.dispatch(Gesture(.up, .left))
        #expect(reported().count == 1)
        #expect(reported().first?.0 == Gesture(.up, .left))
        #expect(reported().first?.1 == .builtIn(.undo))
    }

    @Test func unboundGestureIsNotReported() {
        let (dispatcher, performer, reported) = Self.makeDispatcher()
        #expect(dispatcher.dispatch(Gesture(.up)) == .unbound)
        #expect(reported().isEmpty)
        #expect(performer.performed.isEmpty)
    }

    @Test func disabledActionIsNotReported() {
        var settings = GestoSettings.default
        settings.disabledActions = [.undo]
        let (dispatcher, performer, reported) = Self.makeDispatcher(settings: settings)
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .disabled(.undo))
        #expect(reported().isEmpty)
        #expect(performer.performed.isEmpty)
    }

    @Test func quitWithConfirmationIsReportedOnceWithTheQuitGesture() {
        let (dispatcher, _, reported) = Self.makeDispatcher()
        dispatcher.dispatch(Self.quit)
        #expect(reported().isEmpty)

        dispatcher.dispatch(Self.quitConfirmation)
        #expect(reported().count == 1)
        #expect(reported().first?.0 == Self.quit)
        #expect(reported().first?.1 == .builtIn(.quitApp))
    }

    @Test func quitWithoutConfirmationIsReportedImmediately() {
        var settings = GestoSettings.default
        settings.quitConfirmation = QuitConfirmation(isEnabled: false)
        let (dispatcher, _, reported) = Self.makeDispatcher(settings: settings)
        dispatcher.dispatch(Self.quit)
        #expect(reported().count == 1)
        #expect(reported().first?.0 == Self.quit)
        #expect(reported().first?.1 == .builtIn(.quitApp))
    }

    @Test func cancelledConfirmationForgetsTheQuitGesture() {
        let (dispatcher, _, reported) = Self.makeDispatcher()
        dispatcher.dispatch(Self.quit)
        dispatcher.cancelPendingConfirmation()
        dispatcher.dispatch(Self.quitConfirmation)
        #expect(reported().isEmpty)
    }

    @Test func openAppMenuIsNeverReported() {
        let (dispatcher, performer, reported) = Self.makeDispatcher()
        dispatcher.dispatch(Gesture(.down))
        #expect(reported().isEmpty)
        #expect(performer.performed.isEmpty)
    }
}
