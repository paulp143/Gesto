#if os(Linux)
import Foundation
import GestoLinuxKit

/// The one-shot timer of the search menu coordinator (issue #230): one sleeping task, no polling. A new `schedule`
/// replaces the waiting one, and `cancel` stops it, so at most one action is ever pending.
@MainActor
public final class TaskOneShotTimer: LinuxOneShotTimer {
    private var task: Task<Void, Never>?

    public init() {}

    public func schedule(afterMilliseconds: Int, _ action: @escaping @MainActor () -> Void) {
        task?.cancel()
        task = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(afterMilliseconds))
            guard !Task.isCancelled else { return }
            action()
        }
    }

    public func cancel() {
        task?.cancel()
        task = nil
    }
}
#endif
