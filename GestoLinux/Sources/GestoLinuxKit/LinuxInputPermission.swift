import GestoCore

/// Linux has no permission prompt. Access means: `/dev/uinput` is writable and at least one
/// `/dev/input/event*` node is readable.
@MainActor
public final class LinuxInputPermission: GestureInputPermission {
    /// The two system checks, injected so tests need no real devices.
    public struct Probe: Sendable {
        public var canWriteUInput: @Sendable () -> Bool
        public var canReadAnyEventDevice: @Sendable () -> Bool

        public init(
            canWriteUInput: @escaping @Sendable () -> Bool,
            canReadAnyEventDevice: @escaping @Sendable () -> Bool
        ) {
            self.canWriteUInput = canWriteUInput
            self.canReadAnyEventDevice = canReadAnyEventDevice
        }
    }

    /// Printed when access is missing.
    public static let advice = """
    Gesto needs read access to /dev/input/event* and write access to /dev/uinput.
    For the spike, run it with sudo. A permanent setup (udev rule plus the "input" group) is issue #171.
    Warning: members of the "input" group can read every keyboard, which is keylogger-level access.
    """

    private let probe: Probe
    private let printAdvice: @MainActor (String) -> Void
    public private(set) var hasRequestedGrant = false

    public init(probe: Probe, printAdvice: @escaping @MainActor (String) -> Void) {
        self.probe = probe
        self.printAdvice = printAdvice
    }

    public var isGranted: Bool {
        probe.canWriteUInput() && probe.canReadAnyEventDevice()
    }

    public func requestGrant() {
        hasRequestedGrant = true
        printAdvice(Self.advice)
    }

    public func openSettings() {
        hasRequestedGrant = true
        printAdvice(Self.advice)
    }

    /// Linux sends no change events; the spike is restarted after the rights are fixed.
    public func startObserving(_ onChange: @escaping @MainActor () -> Void) {}

    public func stopObserving() {}
}
