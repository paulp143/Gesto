import Foundation
import GestoCore
import Testing

@MainActor
private final class Counter {
    var value = 0
}

@MainActor
private final class Presence {
    var events: [Bool] = []
}

/// Runs `body` with a fresh UserDefaults suite that is removed afterwards. Async twin of `withTestDefaults`.
@MainActor
private func withDefaults<T>(_ body: (UserDefaults) async throws -> T) async rethrows -> T {
    let suiteName = "GestoTests.\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: suiteName) else {
        preconditionFailure("Could not create UserDefaults suite \(suiteName)")
    }
    defer { defaults.removePersistentDomain(forName: suiteName) }
    return try await body(defaults)
}

/// Lets deferred main-actor work run.
@MainActor
private func settle() async {
    for _ in 0..<5 {
        await Task.yield()
    }
}

@MainActor
private struct Harness {
    let controller: TutorialController
    let factory: FakeTutorialWindowFactory
    let capture: GestureCaptureController
    let source: FakeGestureCaptureSource
    let onboarding: TutorialOnboarding
    let exerciseCalls: Counter
    let presence: Presence

    init(defaults: UserDefaults) {
        let factory = FakeTutorialWindowFactory()
        let source = FakeGestureCaptureSource()
        let capture = GestureCaptureController()
        capture.attach(source)
        let onboarding = TutorialOnboarding(defaults: defaults)
        let exerciseCalls = Counter()
        let presence = Presence()
        let controller = TutorialController(
            factory: factory,
            capture: capture,
            onboarding: onboarding,
            exercises: {
                exerciseCalls.value += 1
                return [.anyGesture]
            }
        )
        controller.onWindowPresenceChange = { presence.events.append($0) }
        self.controller = controller
        self.factory = factory
        self.capture = capture
        self.source = source
        self.onboarding = onboarding
        self.exerciseCalls = exerciseCalls
        self.presence = presence
    }
}

@MainActor
@Suite("Tutorial controller")
struct TutorialControllerTests {
    @Test("Opens when permission is granted and the tutorial is unfinished")
    func opensWhenGrantedAndUnfinished() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.startIfNeeded(isPermissionGranted: true)
            #expect(harness.factory.makeCount == 1)
            #expect(harness.factory.last?.showCount == 1)
            #expect(harness.presence.events == [true])
            #expect(harness.controller.isWindowOpen)
            #expect(harness.controller.model != nil)
        }
    }

    @Test("Ignores a missing permission")
    func ignoresMissingPermission() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.startIfNeeded(isPermissionGranted: false)
            #expect(harness.factory.makeCount == 0)
        }
    }

    @Test("Ignores the finished flag")
    func ignoresFinishedFlag() {
        withTestDefaults { defaults in
            TutorialOnboarding(defaults: defaults).markFinished()
            let harness = Harness(defaults: defaults)
            harness.controller.startIfNeeded(isPermissionGranted: true)
            #expect(harness.factory.makeCount == 0)
        }
    }

    @Test("Starting if needed is re-entrant")
    func startIfNeededIsReentrant() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.startIfNeeded(isPermissionGranted: true)
            harness.controller.startIfNeeded(isPermissionGranted: true)
            #expect(harness.factory.makeCount == 1)
            #expect(harness.factory.last?.showCount == 1)
        }
    }

    @Test("Start re-shows an open window")
    func startReshowsOpenWindow() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.startIfNeeded(isPermissionGranted: true)
            harness.controller.start()
            #expect(harness.factory.makeCount == 1)
            #expect(harness.factory.last?.showCount == 2)
        }
    }

    @Test("Start ignores the flag (issue #103 entry point)")
    func startIgnoresFlag() {
        withTestDefaults { defaults in
            TutorialOnboarding(defaults: defaults).markFinished()
            let harness = Harness(defaults: defaults)
            harness.controller.start()
            #expect(harness.factory.makeCount == 1)
        }
    }

    @Test("Start leaves an unset flag unset")
    func startLeavesUnsetFlagUnset() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.start()
            #expect(!harness.onboarding.isFinished)
        }
    }

    @Test("A restarted tutorial that is skipped keeps the flag set")
    func restartedSkipKeepsFlagSet() {
        withTestDefaults { defaults in
            TutorialOnboarding(defaults: defaults).markFinished()
            let harness = Harness(defaults: defaults)
            harness.controller.start()
            harness.controller.model?.skip()
            #expect(harness.onboarding.isFinished)
        }
    }

    @Test("A restarted tutorial that is closed by the user keeps the flag set")
    func restartedUserCloseKeepsFlagSet() {
        withTestDefaults { defaults in
            TutorialOnboarding(defaults: defaults).markFinished()
            let harness = Harness(defaults: defaults)
            harness.controller.start()
            harness.factory.last?.simulateUserClose()
            #expect(harness.onboarding.isFinished)
            #expect(!harness.controller.isWindowOpen)
        }
    }

    @Test("A user close marks the flag and releases everything")
    func userCloseMarksFlagAndReleases() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.startIfNeeded(isPermissionGranted: true)
            let window = harness.factory.last
            window?.sendKey(true)
            #expect(harness.capture.owner == .tutorial)
            window?.simulateUserClose()
            #expect(TutorialOnboarding(defaults: defaults).isFinished)
            #expect(harness.presence.events == [true, false])
            #expect(harness.controller.model == nil)
            #expect(!harness.controller.isWindowOpen)
            #expect(harness.capture.owner == nil)
            #expect(window?.closeCount == 0)
        }
    }

    @Test("Skipping marks the flag at once and closes deferred")
    func skipMarksFlagAndClosesDeferred() async {
        await withDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.startIfNeeded(isPermissionGranted: true)
            let window = harness.factory.last
            harness.controller.model?.skip()
            #expect(TutorialOnboarding(defaults: defaults).isFinished)
            #expect(window?.closeCount == 0)
            await settle()
            #expect(window?.closeCount == 1)
            #expect(harness.presence.events == [true, false])
        }
    }

    @Test("Completing the tutorial marks the flag and closes")
    func completingMarksFlag() async {
        await withDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.startIfNeeded(isPermissionGranted: true)
            let window = harness.factory.last
            let model = harness.controller.model
            window?.sendKey(true)
            harness.source.deliver(.gesture(Gesture(.up)))
            await settle()
            model?.continueToNextStep()
            model?.continueToNextStep()
            model?.continueToNextStep()
            #expect(TutorialOnboarding(defaults: defaults).isFinished)
            await settle()
            #expect(window?.closeCount == 1)
            #expect(!harness.controller.isWindowOpen)
        }
    }

    @Test("A late close of an old window is ignored")
    func lateCloseOfOldWindowIgnored() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.start()
            let first = harness.factory.last
            let staleClose = first?.onClose
            first?.simulateUserClose()
            harness.controller.start()
            staleClose?()
            #expect(harness.controller.isWindowOpen)
            #expect(harness.presence.events == [true, false, true])
        }
    }

    @Test("Key changes arm and disarm the capture")
    func keyChangesArmAndDisarm() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.start()
            harness.factory.last?.sendKey(true)
            #expect(harness.capture.owner == .tutorial)
            harness.factory.last?.sendKey(false)
            #expect(harness.capture.owner == nil)
        }
    }

    @Test("An input status change re-arms the capture")
    func inputStatusChangeRearms() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.start()
            harness.source.canCapture = false
            harness.factory.last?.sendKey(true)
            #expect(harness.controller.model?.availability == .inputUnavailable)
            harness.source.canCapture = true
            harness.controller.inputStatusDidChange()
            #expect(harness.capture.owner == .tutorial)
        }
    }

    @Test("Exercises are taken once per start")
    func exercisesAreSnapshotPerStart() {
        withTestDefaults { defaults in
            let harness = Harness(defaults: defaults)
            harness.controller.startIfNeeded(isPermissionGranted: true)
            #expect(harness.exerciseCalls.value == 1)
            harness.controller.start()
            #expect(harness.exerciseCalls.value == 1)
        }
    }
}
