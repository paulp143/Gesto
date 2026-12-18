import GestoCore

/// Collects the feedback the event tap sends, on the main actor.
@MainActor
final class RecordingFeedbackPresenter: GestureFeedbackPresenter {
    private(set) var received: [StrokeFeedback] = []

    func present(_ feedback: StrokeFeedback) {
        received.append(feedback)
    }
}

/// Records every surface call in order.
@MainActor
final class RecordingFeedbackSurface: GestureFeedbackSurface {
    enum Call: Equatable {
        case beginStroke(GesturePoint)
        case setTrail([GesturePoint])
        /// `hints` defaults to `[]`, so expectations without hints mean "no hint lines".
        case setHUDText(String, hints: [String] = [])
        case setHUDGesture(Gesture, name: String?, hints: [String] = [])
        case hideTrail
        case hideHUD
    }

    var calls: [Call] = []

    func beginStroke(at origin: GesturePoint) { calls.append(.beginStroke(origin)) }
    func setTrail(_ points: [GesturePoint]) { calls.append(.setTrail(points)) }
    func setHUDText(_ text: String, hints: [String]) { calls.append(.setHUDText(text, hints: hints)) }
    func setHUDGesture(_ gesture: Gesture, name: String?, hints: [String]) {
        calls.append(.setHUDGesture(gesture, name: name, hints: hints))
    }
    func hideTrail() { calls.append(.hideTrail) }
    func hideHUD() { calls.append(.hideHUD) }
}

/// Timer that only fires when the test calls `fire()`.
@MainActor
final class ManualOneShotTimer: OneShotTimer {
    private(set) var pendingDelay: Duration?
    private(set) var cancelCount = 0
    private var pendingAction: (@MainActor () -> Void)?

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) {
        pendingDelay = delay
        pendingAction = action
    }

    func cancel() {
        cancelCount += 1
        pendingDelay = nil
        pendingAction = nil
    }

    /// Runs and clears the pending action, if any.
    func fire() {
        let action = pendingAction
        pendingAction = nil
        pendingDelay = nil
        action?()
    }
}
