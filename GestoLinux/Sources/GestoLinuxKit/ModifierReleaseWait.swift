import GestoCore

/// The actions of gestures under X11 that wait until the modifiers of the trigger are up (issue #282): the gate says
/// when, the queue holds them. Pure but for the time limit; the caller reads the held modifiers.
@MainActor
public final class ModifierReleaseWait {
    private var gate = ModifierReleaseGate()
    private let makeTimer: @MainActor () -> any LinuxOneShotTimer
    private let onTimeout: @MainActor () -> Void
    private lazy var queue = ReleaseQueue(makeTimer: makeTimer, onTimeout: { [weak self] in
        _ = self?.gate.flush()
        self?.onTimeout()
    })

    /// `onTimeout`: the actions were dropped by the time limit.
    public init(
        makeTimer: @escaping @MainActor () -> any LinuxOneShotTimer, onTimeout: @escaping @MainActor () -> Void = {}
    ) {
        self.makeTimer = makeTimer
        self.onTimeout = onTimeout
    }

    public var isWaiting: Bool { gate.isWaiting }

    /// Runs `action` once `required` is up, after the actions that already wait; at once if `held` shows none of it,
    /// or cannot be read.
    public func wait(
        for required: PointerModifiers, held: PointerModifiers?, then action: @escaping @MainActor () -> Void
    ) {
        queue.append(action)
        if gate.begin(required: required, held: held) == .runNow { queue.run() }
    }

    /// The held modifiers changed; `held` is read only while something waits.
    public func modifiersChanged(held: @autoclosure () -> PointerModifiers?) {
        guard gate.isWaiting, gate.modifiersChanged(held: held()) else { return }
        queue.run()
    }

    /// Nothing waits any more. An action that runs right now, and those after it, are not affected.
    public func drop() {
        _ = gate.flush()
        queue.drop()
    }
}
