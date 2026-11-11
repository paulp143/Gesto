import Testing
@testable import GestoCore

/// Input source that records calls instead of installing a hook.
@MainActor
private final class FakeInputSource: GestureInputSource {
    private(set) var isRunning = false
    private(set) var startCount = 0
    private(set) var stopCount = 0
    var failsToStart = false

    func start() throws(GestureInputError) {
        startCount += 1
        if failsToStart { throw .eventHookUnavailable }
        isRunning = true
    }

    func stop() {
        stopCount += 1
        isRunning = false
    }
}

/// Permission whose state the test controls. `calls` records the order of interactions.
@MainActor
private final class FakePermission: GestureInputPermission {
    private var granted: Bool
    var hasRequestedGrant: Bool
    private(set) var calls: [String] = []
    private(set) var requestGrantCount = 0
    private(set) var openSettingsCount = 0
    private(set) var startObservingCount = 0
    private var onChange: (@MainActor () -> Void)?

    init(granted: Bool, requested: Bool = false) {
        self.granted = granted
        self.hasRequestedGrant = requested
    }

    var isGranted: Bool {
        calls.append("isGranted")
        return granted
    }

    var isObserving: Bool { onChange != nil }

    func requestGrant() {
        requestGrantCount += 1
        hasRequestedGrant = true
        calls.append("requestGrant")
    }

    func openSettings() {
        openSettingsCount += 1
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        startObservingCount += 1
        calls.append("startObserving")
        self.onChange = onChange
    }

    func stopObserving() {
        onChange = nil
    }

    /// Simulates the platform change event (e.g. the Accessibility notification).
    func simulateChange(granted: Bool) {
        self.granted = granted
        onChange?()
    }
}

@Suite("GestureInputController")
@MainActor
struct GestureInputControllerTests {
    @Test func statusCases() {
        #expect(GestureInputStatus.allCases == [.inactive, .permissionMissing, .running, .unavailable])
    }
}
