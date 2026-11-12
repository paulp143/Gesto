import Testing
@testable import GestoCore

/// Input source that records calls instead of installing a hook.
@MainActor
private final class FakeInputSource: GestureInputSource {
    private(set) var isRunning = false
    private(set) var startCount = 0
    private(set) var stopCount = 0
    var failsToStart = false
    /// Called at the start of every `start()`, before it can fail. Lets a test observe the
    /// permission state at the exact moment the hook is requested.
    var onStart: (@MainActor () -> Void)?

    func start() throws(GestureInputError) {
        startCount += 1
        onStart?()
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
    private(set) var granted: Bool
    var hasRequestedGrant: Bool
    private(set) var calls: [String] = []
    private(set) var requestGrantCount = 0
    private(set) var openSettingsCount = 0
    private(set) var startObservingCount = 0
    private var onChange: (@MainActor () -> Void)?
    /// When `true`, `stopObserving()` keeps the callback, modelling a notification that is
    /// already in flight when the controller deactivates.
    var retainsCallbackAfterStop = false
    /// When `true`, the change callback fires synchronously inside `startObserving`.
    var firesOnStartObserving = false
    /// When `true`, `requestGrant()` grants the permission and fires the change callback
    /// synchronously, like a user who accepts the system prompt immediately.
    var grantsDuringRequest = false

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
        if grantsDuringRequest {
            granted = true
            onChange?()
        }
    }

    func openSettings() {
        openSettingsCount += 1
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        startObservingCount += 1
        calls.append("startObserving")
        self.onChange = onChange
        if firesOnStartObserving { onChange() }
    }

    func stopObserving() {
        if !retainsCallbackAfterStop { onChange = nil }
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

/// Records whether the permission was granted at each `start()` call.
@MainActor
private final class GrantLog {
    var grantedAtStart: [Bool] = []
}

/// Records `isEnabled` at each `start()` call.
@MainActor
private final class EnabledLog {
    var enabledAtStart: [Bool] = []
}

/// Collects permission callbacks.
@MainActor
private final class PermissionRecorder {
    var values: [Bool] = []
}

/// Ordered record of both callbacks, to assert their sequence.
@MainActor
private final class CallbackLog {
    var entries: [String] = []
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
        #expect(GestureInputStatus.allCases == [.inactive, .paused, .permissionMissing, .running, .unavailable])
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

    // MARK: - Lifecycle

    @Test func refreshAfterDeactivateDoesNothing() {
        let (controller, source, _) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.activate()
        controller.deactivate()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.refresh()
        #expect(source.startCount == 1)
        #expect(controller.status == .inactive)
        #expect(recorder.statuses.isEmpty)
    }

    @Test func lateChangeCallbackAfterDeactivateDoesNothing() {
        // The platform may still deliver a notification that was in flight during deactivate.
        let (controller, source, permission) = makeController(granted: true)
        permission.retainsCallbackAfterStop = true
        controller.activate()
        controller.deactivate()
        permission.simulateChange(granted: true)
        #expect(source.startCount == 1)
        #expect(!source.isRunning)
        #expect(controller.status == .inactive)
    }

    @Test func reactivationRegistersObserverAgain() {
        let (controller, source, permission) = makeController(granted: true)
        controller.activate()
        controller.deactivate()
        controller.activate()
        #expect(permission.startObservingCount == 2)
        #expect(permission.isObserving)
        #expect(source.startCount == 2)
        #expect(controller.status == .running)
        permission.simulateChange(granted: false)
        #expect(!source.isRunning)
        #expect(controller.status == .permissionMissing)
    }

    @Test func reactivationWithMissingPermissionDoesNotPromptTwice() {
        let (controller, _, permission) = makeController(granted: false)
        controller.activate()
        controller.deactivate()
        controller.activate()
        #expect(permission.requestGrantCount == 1)
    }

    @Test func deactivateWhilePermissionMissingDoesNotCallStop() {
        let (controller, source, _) = makeController(granted: false)
        controller.activate()
        controller.deactivate()
        #expect(source.stopCount == 0)
        #expect(controller.status == .inactive)
    }

    @Test func deactivateWhileUnavailableDoesNotCallStop() {
        let (controller, source, _) = makeController(granted: true)
        source.failsToStart = true
        controller.activate()
        controller.deactivate()
        #expect(source.stopCount == 0)
        #expect(controller.status == .inactive)
    }

    // MARK: - Unavailable hook

    @Test func unavailableThenRevokedBecomesPermissionMissingWithoutStop() {
        let (controller, source, permission) = makeController(granted: true)
        source.failsToStart = true
        controller.activate()
        #expect(controller.status == .unavailable)
        permission.simulateChange(granted: false)
        #expect(controller.status == .permissionMissing)
        #expect(source.stopCount == 0)
        #expect(source.startCount == 1)
    }

    @Test func unavailableActivationDoesNotPrompt() {
        let (controller, source, permission) = makeController(granted: true)
        source.failsToStart = true
        controller.activate()
        #expect(controller.status == .unavailable)
        #expect(permission.requestGrantCount == 0)
    }

    // MARK: - Status callbacks

    @Test func statusCallbackSequenceAcrossLifecycle() {
        let (controller, _, permission) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.activate()
        permission.simulateChange(granted: false)
        permission.simulateChange(granted: true)
        controller.deactivate()
        #expect(recorder.statuses == [.running, .permissionMissing, .running, .inactive])
    }

    @Test func statusCallbackSequenceAcrossReactivation() {
        let (controller, _, _) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.activate()
        controller.deactivate()
        controller.activate()
        #expect(recorder.statuses == [.running, .inactive, .running])
    }

    @Test func onStatusChangeSetAfterActivateMissesFirstStatus() {
        // Documented contract: the callback must be set before `activate()` to see the first status.
        let (controller, _, permission) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.activate()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.refresh()
        #expect(recorder.statuses.isEmpty)
        permission.simulateChange(granted: false)
        #expect(recorder.statuses == [.permissionMissing])
    }

    // MARK: - Ordering and re-entrancy

    @Test func untrustedActivationChecksPermissionBeforePrompting() {
        let (controller, _, permission) = makeController(granted: false)
        controller.activate()
        #expect(Array(permission.calls.prefix(3)) == ["startObserving", "isGranted", "requestGrant"])
    }

    @Test func changeCallbackFiringDuringStartObservingStartsOnce() {
        let (controller, source, permission) = makeController(granted: true)
        permission.firesOnStartObserving = true
        controller.activate()
        #expect(source.startCount == 1)
        #expect(controller.status == .running)
        #expect(permission.requestGrantCount == 0)
    }

    @Test func grantDuringPromptStartsHookAndPromptsOnce() {
        let (controller, source, permission) = makeController(granted: false)
        permission.grantsDuringRequest = true
        controller.activate()
        #expect(permission.requestGrantCount == 1)
        #expect(source.startCount == 1)
        #expect(controller.status == .running)
    }

    // MARK: - Invariant

    @Test func startIsNeverCalledWhileNotGranted() {
        let (controller, source, permission) = makeController(granted: false)
        let log = GrantLog()
        source.onStart = { log.grantedAtStart.append(permission.granted) }
        controller.activate()
        permission.simulateChange(granted: true)
        permission.simulateChange(granted: false)
        permission.simulateChange(granted: true)
        source.failsToStart = true
        permission.simulateChange(granted: false)
        permission.simulateChange(granted: true)
        controller.refresh()
        #expect(!log.grantedAtStart.isEmpty)
        #expect(log.grantedAtStart.allSatisfy { $0 })
    }

    // MARK: - Pause (issue #50)

    @Test func pausedBeforeActivateNeverStartsHook() {
        let (controller, source, permission) = makeController(granted: true)
        controller.isEnabled = false
        controller.activate()
        #expect(source.startCount == 0)
        #expect(controller.status == .paused)
        #expect(permission.isObserving)
    }

    @Test func pauseWhileRunningRemovesHook() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        controller.isEnabled = false
        #expect(source.stopCount == 1)
        #expect(!source.isRunning)
        #expect(controller.status == .paused)
    }

    @Test func resumeReinstallsHook() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        controller.isEnabled = false
        controller.isEnabled = true
        #expect(source.startCount == 2)
        #expect(source.isRunning)
        #expect(controller.status == .running)
    }

    @Test func resumeWithoutPermissionReportsMissing() {
        let (controller, source, _) = makeController(granted: false, requested: true)
        controller.activate()
        controller.isEnabled = false
        controller.isEnabled = true
        #expect(controller.status == .permissionMissing)
        #expect(source.startCount == 0)
    }

    @Test func permissionGrantWhilePausedKeepsHookRemoved() {
        let (controller, source, permission) = makeController(granted: false, requested: true)
        controller.isEnabled = false
        controller.activate()
        permission.simulateChange(granted: true)
        #expect(source.startCount == 0)
        #expect(controller.status == .paused)
    }

    @Test func pausedFirstLaunchDoesNotPrompt() {
        let (controller, _, permission) = makeController(granted: false, requested: false)
        controller.isEnabled = false
        controller.activate()
        #expect(permission.requestGrantCount == 0)
    }

    @Test func settingSameEnabledValueDoesNothing() {
        let (controller, source, _) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.activate()
        controller.isEnabled = true
        controller.isEnabled = true
        #expect(source.startCount == 1)
        #expect(source.stopCount == 0)
        #expect(recorder.statuses == [.running])
    }

    @Test func enabledChangeBeforeActivateTouchesNothing() {
        let (controller, source, _) = makeController(granted: true)
        controller.isEnabled = false
        controller.isEnabled = true
        #expect(source.startCount == 0)
        #expect(source.stopCount == 0)
        #expect(controller.status == .inactive)
    }

    @Test func deactivateWhilePausedDoesNotStopAgain() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        controller.isEnabled = false
        controller.deactivate()
        #expect(source.stopCount == 1)
        #expect(controller.status == .inactive)
    }

    @Test func pauseStatusSequence() {
        let (controller, _, _) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.activate()
        controller.isEnabled = false
        controller.isEnabled = true
        controller.deactivate()
        #expect(recorder.statuses == [.running, .paused, .running, .inactive])
    }

    @Test func startIsNeverCalledWhilePaused() {
        let (controller, source, permission) = makeController(granted: false, requested: true)
        let log = EnabledLog()
        source.onStart = { log.enabledAtStart.append(controller.isEnabled) }
        controller.activate()
        permission.simulateChange(granted: true)
        controller.isEnabled = false
        permission.simulateChange(granted: true)
        controller.refresh()
        controller.isEnabled = true
        permission.simulateChange(granted: false)
        permission.simulateChange(granted: true)
        #expect(!log.enabledAtStart.isEmpty)
        #expect(log.enabledAtStart.allSatisfy { $0 })
    }

    // MARK: - Permission state (issue #51)

    @Test func permissionStateStartsFalse() {
        let (controller, _, _) = makeController(granted: true)
        #expect(controller.isPermissionGranted == false)
    }

    @Test func permissionStateFollowsRefresh() {
        let (controller, _, permission) = makeController(granted: true)
        controller.activate()
        #expect(controller.isPermissionGranted)
        permission.simulateChange(granted: false)
        #expect(!controller.isPermissionGranted)
    }

    @Test func permissionCallbackFiresOnlyOnChange() {
        let (controller, _, permission) = makeController(granted: false, requested: true)
        let recorder = PermissionRecorder()
        controller.onPermissionChange = { recorder.values.append($0) }
        controller.activate()
        controller.refresh()
        permission.simulateChange(granted: true)
        permission.simulateChange(granted: true)
        permission.simulateChange(granted: false)
        #expect(recorder.values == [true, false])
    }

    @Test func permissionStateUpdatesWhilePaused() {
        let (controller, _, permission) = makeController(granted: false, requested: true)
        controller.isEnabled = false
        controller.activate()
        permission.simulateChange(granted: true)
        #expect(controller.isPermissionGranted)
        #expect(controller.status == .paused)
    }

    // MARK: - Re-entrancy and ordering (ship review)

    @Test func enabledChangeAfterDeactivateDoesNotRestartHook() {
        let (controller, source, _) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.activate()
        controller.deactivate()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.isEnabled = false
        controller.isEnabled = true
        #expect(source.startCount == 1)
        #expect(!source.isRunning)
        #expect(controller.status == .inactive)
        #expect(recorder.statuses.isEmpty)
    }

    @Test func permissionCallbackPrecedesStatusCallbackInSameRefresh() {
        let (controller, _, permission) = makeController(granted: false, requested: true)
        let log = CallbackLog()
        controller.onPermissionChange = { log.entries.append("permission(\($0))") }
        controller.onStatusChange = { log.entries.append("status(\($0))") }
        controller.activate()
        log.entries.removeAll()
        permission.simulateChange(granted: true)
        permission.simulateChange(granted: false)
        #expect(log.entries == [
            "permission(true)", "status(running)",
            "permission(false)", "status(permissionMissing)",
        ])
    }

    @Test func pausingInsidePermissionCallbackLeavesHookStoppedAndStatusPaused() {
        let (controller, source, permission) = makeController(granted: false, requested: true)
        let recorder = StatusRecorder()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.onPermissionChange = { [unowned controller] granted in
            if granted { controller.isEnabled = false }
        }
        controller.activate()
        permission.simulateChange(granted: true)
        #expect(!source.isRunning)
        #expect(source.startCount == 0)
        #expect(controller.status == .paused)
        #expect(recorder.statuses.last == .paused)
    }

    @Test func resumingInsideStatusCallbackConvergesToRunning() {
        let (controller, source, _) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.isEnabled = false
        controller.onStatusChange = { [unowned controller] status in
            recorder.statuses.append(status)
            if status == .paused { controller.isEnabled = true }
        }
        controller.activate()
        #expect(controller.status == .running)
        #expect(source.isRunning)
        #expect(source.startCount == 1)
        #expect(recorder.statuses == [.paused, .running])
    }

    @Test func deactivatingInsidePermissionCallbackNeverStartsHook() {
        let (controller, source, _) = makeController(granted: true)
        controller.onPermissionChange = { [unowned controller] _ in controller.deactivate() }
        controller.activate()
        #expect(source.startCount == 0)
        #expect(!source.isRunning)
        #expect(controller.status == .inactive)
    }
}
