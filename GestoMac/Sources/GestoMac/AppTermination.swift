import AppKit

/// Quits Gesto from the main run loop instead of from the current main-actor job (issue #234).
/// `NSApplication.terminate(_:)` waits in a nested run loop for `reply(toApplicationShouldTerminate:)`, which
/// `AppDelegate` sends from a main-actor task. Inside a main-actor job (a main dispatch queue block) that nested
/// loop cannot drain the main queue, so the reply never comes and Gesto never quits. A run-loop block is not a
/// main-queue block, so from there the nested loop drains the queue. Every programmatic quit goes through
/// `terminateFromMainRunLoop()`; a menu item action is already a run-loop callout and may call `terminate` directly.
/// Limit: the block only helps if it runs from the outer run loop. A main-actor job that spins the run loop itself
/// (`NSAlert.runModal()` from a task, `RunLoop.main.run`) runs pending blocks inside its own main-queue job, so a
/// quit scheduled while such a job is running would deadlock again. Never schedule a quit next to one.
enum AppTermination {
    /// Runs `action` on a later turn of the main run loop, in its common modes (default, menu tracking, modal
    /// panels). Never synchronously.
    @MainActor
    static func performOnMainRunLoop(_ action: @escaping @MainActor @Sendable () -> Void) {
        RunLoop.main.perform(inModes: [.common]) {
            // Blocks scheduled on the main run loop run only on the main thread, which is the main actor's
            // executor; `assumeIsolated` traps if that ever stops being true.
            MainActor.assumeIsolated { action() }
        }
    }

    /// `NSApplication.shared.terminate(nil)`, scheduled with `performOnMainRunLoop`. The update install quits
    /// through this after the swap.
    @MainActor
    static func terminateFromMainRunLoop() {
        performOnMainRunLoop { NSApplication.shared.terminate(nil) }
    }
}
