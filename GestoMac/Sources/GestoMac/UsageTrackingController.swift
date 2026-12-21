import AppKit
import Foundation
import GestoCore

extension TaskOneShotTimer: UsageFlushTimer {}

/// Mac composition of the usage statistics (issues #214, #215). Counts what the dispatcher performs,
/// remembers the host the block-list gate read, and writes the buffer when the Mac sleeps or Gesto quits.
/// Testable on its own, so `AppDelegate` stays a thin wiring layer.
@MainActor
final class UsageTrackingController {
    let recorder: UsageRecorder
    /// Wraps the gate's site source; the recorder reads the host from here. Cleared on every trigger press.
    let siteMemory: RememberingSiteSource

    private let sleepNotifications: NotificationCenter
    private var sleepObserver: (any NSObjectProtocol)?

    /// Gregorian calendar in the current time zone, so days follow the user's local midnight.
    static func defaultCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    init(
        store: any UsageStore,
        siteSource: any ActiveSiteSource,
        frontmostBundleIdentifier: @escaping @MainActor () -> String?,
        isEnabled: Bool,
        timer: any UsageFlushTimer = TaskOneShotTimer(),
        calendar: Calendar = UsageTrackingController.defaultCalendar(),
        now: @escaping @MainActor () -> Date = { Date() },
        sleepNotifications: NotificationCenter = NSWorkspace.shared.notificationCenter
    ) {
        let memory = RememberingSiteSource(wrapping: siteSource)
        siteMemory = memory
        recorder = UsageRecorder(
            store: store,
            timer: timer,
            calendar: calendar,
            now: now,
            context: { UsageContext(bundleIdentifier: frontmostBundleIdentifier(), siteHost: memory.lastHost) },
            isEnabled: isEnabled
        )
        self.sleepNotifications = sleepNotifications
        sleepObserver = sleepNotifications.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            // AppKit posts workspace notifications on the main thread, where the flush runs at once. From any
            // other thread the flush hops to the main actor instead of trapping in `assumeIsolated`.
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.recorder.flush()
                }
            } else {
                Task { @MainActor in
                    self?.recorder.flush()
                }
            }
        }
    }

    /// A trigger press starts a new gesture: the host of the previous page must not leak into it.
    func triggerPressed() {
        siteMemory.forget()
    }

    /// A gesture the dispatcher performed.
    func gesturePerformed(_ gesture: Gesture, _ action: BoundAction) {
        recorder.record(gesture: gesture, action: action)
    }

    /// The app ring opened with `gesture`; counted as the built-in app-menu action.
    func menuOpened(by gesture: Gesture) {
        recorder.record(gesture: gesture, action: .builtIn(.openAppMenu))
    }

    /// The search menu opened with `gesture`; counted as the built-in search-menu action (issue #229).
    /// The chosen entry and the searched text are never counted.
    func searchMenuOpened(by gesture: Gesture) {
        recorder.record(gesture: gesture, action: .builtIn(.searchMenu))
    }

    /// The function menu opened with `gesture` (issue #318). The chosen entry is never counted.
    func functionMenuOpened(by gesture: Gesture) {
        recorder.record(gesture: gesture, action: .builtIn(.appFunctionMenu))
    }

    /// An app was picked in the ring.
    func ringLaunched(_ app: LauncherApp) {
        recorder.recordRingLaunch(app)
    }

    /// Follows the statistics switch in the settings.
    func apply(_ settings: GestoSettings) {
        recorder.setEnabled(settings.collectsStatistics)
    }

    /// `true` while counts wait for the next write.
    var hasPendingCounts: Bool {
        recorder.pendingKeyCount > 0
    }

    /// Writes the buffer, but returns after `timeout` at the latest, so a slow disk never blocks quitting.
    func flushBeforeTermination(timeout: Duration = .seconds(2)) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let once = ResumeOnce(continuation)
            let recorder = self.recorder
            Task { @MainActor in
                await recorder.flushAndWait()
                once.resume()
            }
            Task { @MainActor in
                _ = try? await Task.sleep(for: timeout)
                once.resume()
            }
        }
    }

    /// Removes the sleep observer. Called on termination.
    func invalidate() {
        if let sleepObserver {
            sleepNotifications.removeObserver(sleepObserver)
        }
        sleepObserver = nil
    }
}

/// Resumes a continuation once, whichever of the two racing tasks finishes first.
@MainActor
private final class ResumeOnce {
    private var continuation: CheckedContinuation<Void, Never>?

    init(_ continuation: CheckedContinuation<Void, Never>) {
        self.continuation = continuation
    }

    func resume() {
        continuation?.resume()
        continuation = nil
    }
}
