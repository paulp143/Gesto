/// Runs one action after a delay. Used for the short linger of the direction HUD.
@MainActor
protocol OneShotTimer: AnyObject {
    /// Runs `action` once after `delay`. Replaces any pending action.
    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void)
    /// Drops the pending action, if any.
    func cancel()
}

/// `OneShotTimer` on a structured `Task`. Not a repeating timer and no run-loop source; it is
/// idle when nothing is scheduled.
@MainActor
final class TaskOneShotTimer: OneShotTimer {
    private var task: Task<Void, Never>?

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) {
        task?.cancel()
        task = Task { @MainActor in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            action()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
