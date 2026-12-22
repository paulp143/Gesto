/// The actions of gestures that wait until every modifier of the trigger is up (issue #282). Under X11 and under the
/// GNOME Shell extension alike, nothing is sent while a modifier is held: X would merge it with the shortcut, and the
/// extension holds a grab that would swallow it. A further press of the trigger neither runs nor drops anything; the
/// waiting actions run in the order of their gestures once the modifiers are up. Pure but for the time limit; who
/// finds out that the modifiers are up calls `run`, and whatever makes the actions outdated calls `drop`.
@MainActor
public final class ReleaseQueue {
    /// More than that can only be a mistake; a further action is not taken.
    public static let maximumActions = 8
    /// Counted from the last action: a modifier held longer than that leaves them behind.
    public static let timeoutMilliseconds = 10_000

    private let makeTimer: @MainActor () -> any LinuxOneShotTimer
    private let onTimeout: @MainActor () -> Void
    private var actions: [@MainActor () -> Void] = []
    private var timer: (any LinuxOneShotTimer)?

    /// `onTimeout`: the actions were dropped by the time limit; the caller ends its wait.
    public init(
        makeTimer: @escaping @MainActor () -> any LinuxOneShotTimer, onTimeout: @escaping @MainActor () -> Void = {}
    ) {
        self.makeTimer = makeTimer
        self.onTimeout = onTimeout
    }

    public var isEmpty: Bool { actions.isEmpty }

    public func append(_ action: @escaping @MainActor () -> Void) {
        guard actions.count < Self.maximumActions else { return }
        actions.append(action)
        timer?.cancel()
        let next = makeTimer()
        timer = next
        next.schedule(afterMilliseconds: Self.timeoutMilliseconds) { [weak self] in
            guard let self, !self.actions.isEmpty else { return }
            self.drop()
            self.onTimeout()
        }
    }

    /// Runs every waiting action, oldest first, each once. An action that is added by one of them waits anew.
    public func run() {
        let waiting = actions
        drop()
        for action in waiting { action() }
    }

    public func drop() {
        actions = []
        timer?.cancel()
        timer = nil
    }
}
