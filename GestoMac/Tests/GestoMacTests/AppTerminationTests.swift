import AppKit
import Foundation
import Testing

/// Result box for the probe; main-actor isolated, so it is Sendable.
@MainActor
private final class ProbeResult {
    var drained: Bool?
    var ran = false
}

/// Calls `schedule` from inside the current main-actor job, like `UpdateInstallController.confirm()` calls
/// `terminateApp`. The scheduled block does what `terminate:` does with `.terminateLater`: it enqueues main-queue
/// work and spins a nested run loop waiting for it. Returns whether the main queue drained during that nested
/// loop; nil if the scheduled block never ran within `timeout`.
@MainActor
private func mainQueueDrains(
    whenScheduledBy schedule: @MainActor (@escaping @MainActor @Sendable () -> Void) -> Void,
    nestedLoop: TimeInterval = 0.3,
    timeout: Duration = .seconds(2)
) async throws -> Bool? {
    let result = ProbeResult()
    schedule {
        let reply = ProbeResult()
        DispatchQueue.main.async { MainActor.assumeIsolated { reply.ran = true } }
        let deadline = Date(timeIntervalSinceNow: nestedLoop)
        while !reply.ran, Date() < deadline {
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
        result.drained = reply.ran
    }
    let end = ContinuousClock.now + timeout
    while result.drained == nil, ContinuousClock.now < end {
        // Suspends the job, so the main run loop turns and can run the scheduled block.
        try await Task.sleep(for: .milliseconds(5))
    }
    return result.drained
}

/// The positive proof (from the main run loop, the nested loop of `terminate:` drains the main queue and Gesto
/// quits) lives in scripts/tests/test-app-termination.sh, which runs a real `NSApplication` in its own process.
/// It cannot live here: Swift Testing interleaves main-actor tests of other suites at suspension points, and
/// suites that spin `RunLoop.main` themselves (settings, gestures, tutorial) can run a pending run-loop block
/// inside their own main-queue job, which would make such a check fail without a bug. The tests below do not
/// depend on that: the first never leaves its own job, the second only checks when the action runs.
@MainActor
@Suite("App termination from the main run loop (issue #234)", .serialized)
struct AppTerminationTests {
    // Blocks the main thread for `nestedLoop` (0.3 s) by design: the nested loop cannot end early.
    @Test("a direct call inside a main-actor job cannot drain the main queue (the #234 deadlock condition)")
    func directCallStarvesTheMainQueue() async throws {
        #expect(try await mainQueueDrains(whenScheduledBy: { $0() }) == false)
    }

    @Test("performOnMainRunLoop never runs the action synchronously")
    func neverSynchronous() async throws {
        let probe = ProbeResult()
        AppTermination.performOnMainRunLoop { probe.ran = true }
        #expect(!probe.ran)
        let end = ContinuousClock.now + .seconds(2)
        while !probe.ran, ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(probe.ran)
    }
}
