import GestoCore

/// Linux has no permission prompt. Access means: `/dev/uinput` is writable and at least one
/// `/dev/input/event*` node is readable. The one-time setup is a udev rule (issue #171); changes are
/// observed through events (inotify in the platform layer), never polled.
@MainActor
public final class LinuxInputPermission: GestureInputPermission {
    /// The system check, injected so tests need no real devices. Runs on the main actor, only on events.
    public struct Probe: Sendable {
        public var facts: @MainActor @Sendable () -> LinuxAccessFacts

        public init(facts: @escaping @MainActor @Sendable () -> LinuxAccessFacts) {
            self.facts = facts
        }
    }

    private let probe: Probe
    private let observe: @MainActor (@escaping @MainActor () -> Void) -> Void
    private let stopObservingChanges: @MainActor () -> Void
    private let showAdvice: @MainActor (LinuxAccessState) -> Void
    private let openSettingsAction: @MainActor () -> Void
    public private(set) var hasRequestedGrant = false

    public init(
        probe: Probe,
        observe: @escaping @MainActor (@escaping @MainActor () -> Void) -> Void,
        stopObserving: @escaping @MainActor () -> Void,
        showAdvice: @escaping @MainActor (LinuxAccessState) -> Void,
        openSettings: @escaping @MainActor () -> Void
    ) {
        self.probe = probe
        self.observe = observe
        self.stopObservingChanges = stopObserving
        self.showAdvice = showAdvice
        self.openSettingsAction = openSettings
    }

    public var state: LinuxAccessState { LinuxAccessState(probe.facts()) }

    public var isGranted: Bool { state == .granted }

    public func requestGrant() {
        hasRequestedGrant = true
        showAdvice(state)
    }

    public func openSettings() {
        hasRequestedGrant = true
        openSettingsAction()
    }

    public func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        observe(onChange)
    }

    public func stopObserving() {
        stopObservingChanges()
    }
}
