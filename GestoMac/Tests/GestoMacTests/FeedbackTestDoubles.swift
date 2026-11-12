import GestoCore

/// Collects the feedback the event tap sends, on the main actor.
@MainActor
final class RecordingFeedbackPresenter: GestureFeedbackPresenter {
    private(set) var received: [StrokeFeedback] = []

    func present(_ feedback: StrokeFeedback) {
        received.append(feedback)
    }
}
