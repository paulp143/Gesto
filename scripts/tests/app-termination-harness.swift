import AppKit

/// Harness for scripts/tests/test-app-termination.sh (issue #234). Starts a menu-bar-style app whose delegate
/// answers `.terminateLater` and replies from a main-actor task, like Gesto's `AppDelegate`. Then it quits from
/// inside a main-actor task, like the update install does:
/// - `fixed`: through `AppTermination.terminateFromMainRunLoop()`; must end cleanly ("clean exit", status 0).
/// - `direct`: `NSApplication.shared.terminate(nil)` straight from the task; deadlocks, so the watchdog ends the
///   process with status 3 and "HANG". This proves the harness detects the deadlock at all.
@MainActor
final class HarnessDelegate: NSObject, NSApplicationDelegate {
    private let mode: String

    init(mode: String) {
        self.mode = mode
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The watchdog runs off the main thread, so it fires even while the main queue is stuck.
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
            say("HANG: still running after 5 s, the termination reply never came")
            exit(3)
        }
        let mode = mode
        Task { @MainActor in
            if mode == "direct" {
                NSApplication.shared.terminate(nil)
            } else {
                AppTermination.terminateFromMainRunLoop()
            }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { @MainActor in
            // Cancellation is impossible here; the short wait only stands in for the statistics flush.
            try? await Task.sleep(for: .milliseconds(200))
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        say("clean exit")
    }
}

/// Writes one line to stdout without the C `stdout` global, which Swift 6 rejects as not concurrency-safe.
func say(_ text: String) {
    FileHandle.standardOutput.write(Data((text + "\n").utf8))
}

@main
enum AppTerminationHarness {
    @MainActor
    static func main() {
        let mode = CommandLine.arguments.dropFirst().first ?? "fixed"
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = HarnessDelegate(mode: mode)
        app.delegate = delegate
        // `delegate` is weak in NSApplication; keep ours alive for the whole run.
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
