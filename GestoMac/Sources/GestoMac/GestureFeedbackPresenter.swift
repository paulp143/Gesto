import GestoCore

/// Receives live stroke feedback on the main actor, from inside the event-tap callback.
/// Implementations must return quickly and must treat `.end` while idle as a no-op.
@MainActor
protocol GestureFeedbackPresenter: AnyObject {
    func present(_ feedback: StrokeFeedback)
}
