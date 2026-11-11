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

/// Collects status callbacks. A reference type avoids capturing a mutable local in a
/// main-actor closure.
@MainActor
private final class StatusRecorder {
    var statuses: [GestureInputStatus] = []
}

@MainActor
private func makeController(
    granted: Bool, requested: Bool = false
) -> (controller: GestureInputController, source: FakeInputSource, permission: FakePermission) {
    let source = FakeInputSource()
    let permission = FakePermission(granted: granted, requested: requested)
    return (GestureInputController(source: source, permission: permission), source, permission)
}

@Suite("GestureInputController")
@MainActor
struct GestureInputControllerTests {
    @Test func statusCases() {
        #expect(GestureInputStatus.allCases == [.inactive, .permissionMissing, .running, .unavailable])
    }

    @Test func activateWithoutPermissionCreatesNoHook() {
        let (controller, source, _) = makeController(granted: false)
        controller.activate()
        #expect(source.startCount == 0)
        #expect(!source.isRunning)
        #expect(controller.status == .permissionMissing)
    }

    @Test func activateWithPermissionStartsHook() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        #expect(source.startCount == 1)
        #expect(source.isRunning)
        #expect(controller.status == .running)
    }

    @Test func firstUntrustedActivationRequestsGrantOnce() {
        let (controller, _, permission) = makeController(granted: false)
        controller.activate()
        controller.refresh()
        #expect(permission.requestGrantCount == 1)
        #expect(permission.hasRequestedGrant)
    }

    @Test func laterUntrustedActivationDoesNotPrompt() {
        let (controller, _, permission) = makeController(granted: false, requested: true)
        controller.activate()
        #expect(permission.requestGrantCount == 0)
        #expect(controller.status == .permissionMissing)
    }

    @Test func trustedActivationNeverPrompts() {
        let (controller, _, permission) = makeController(granted: true)
        controller.activate()
        #expect(permission.requestGrantCount == 0)
    }

    @Test func grantAfterLaunchStartsHookWithoutRestart() {
        let (controller, source, permission) = makeController(granted: false)
        controller.activate()
        permission.simulateChange(granted: true)
        #expect(source.startCount == 1)
        #expect(source.isRunning)
        #expect(controller.status == .running)
    }

    @Test func changeEventWithoutActualChangeIsHarmless() {
        let (controller, source, permission) = makeController(granted: false)
        controller.activate()
        permission.simulateChange(granted: false)
        permission.simulateChange(granted: false)
        #expect(source.startCount == 0)
        #expect(source.stopCount == 0)
        #expect(controller.status == .permissionMissing)
    }

    @Test func revokeWhileRunningStopsHook() {
        let (controller, source, permission) = makeController(granted: true)
        controller.activate()
        permission.simulateChange(granted: false)
        #expect(source.stopCount == 1)
        #expect(!source.isRunning)
        #expect(controller.status == .permissionMissing)
    }

    @Test func regrantAfterRevokeRestartsHook() {
        let (controller, source, permission) = makeController(granted: true)
        controller.activate()
        permission.simulateChange(granted: false)
        permission.simulateChange(granted: true)
        #expect(source.startCount == 2)
        #expect(source.isRunning)
        #expect(controller.status == .running)
    }

    @Test func hookFailureReportsUnavailableAndRetries() {
        let (controller, source, _) = makeController(granted: true)
        source.failsToStart = true
        controller.activate()
        #expect(controller.status == .unavailable)
        #expect(!source.isRunning)
        source.failsToStart = false
        controller.refresh()
        #expect(controller.status == .running)
        #expect(source.startCount == 2)
    }

    @Test func refreshWhileRunningDoesNotRestart() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        controller.refresh()
        controller.refresh()
        #expect(source.startCount == 1)
    }

    @Test func statusCallbackFiresOnlyOnChange() {
        let (controller, _, permission) = makeController(granted: false, requested: true)
        let recorder = StatusRecorder()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.activate()
        controller.refresh()
        controller.refresh()
        permission.simulateChange(granted: true)
        #expect(recorder.statuses == [.permissionMissing, .running])
    }

    @Test func refreshBeforeActivateDoesNothing() {
        let (controller, source, _) = makeController(granted: true)
        controller.refresh()
        #expect(source.startCount == 0)
        #expect(controller.status == .inactive)
    }

    @Test func activateObservesBeforeFirstCheckAndIsIdempotent() {
        let (controller, source, permission) = makeController(granted: true)
        controller.activate()
        controller.activate()
        #expect(permission.calls.first == "startObserving")
        #expect(permission.startObservingCount == 1)
        #expect(source.startCount == 1)
    }

    @Test func deactivateStopsHookAndObservation() {
        let (controller, source, permission) = makeController(granted: true)
        controller.activate()
        controller.deactivate()
        #expect(source.stopCount == 1)
        #expect(!source.isRunning)
        #expect(!permission.isObserving)
        #expect(controller.status == .inactive)
        permission.simulateChange(granted: true)
        #expect(source.startCount == 1)
    }

    @Test func openPermissionSettingsForwards() {
        let (controller, _, permission) = makeController(granted: false)
        controller.openPermissionSettings()
        #expect(permission.openSettingsCount == 1)
    }
}
