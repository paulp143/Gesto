import GestoCore

/// Receives app menu feedback on the main actor, from inside the event-tap callback.
/// Implementations must return quickly and must treat `.hide` while closed as a no-op.
@MainActor
protocol AppMenuPresenter: AnyObject {
    func present(_ feedback: AppMenuFeedback)
}
