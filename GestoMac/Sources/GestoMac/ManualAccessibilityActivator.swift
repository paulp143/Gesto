import ApplicationServices
import Foundation

/// The Accessibility calls of `ManualAccessibilityActivator` beyond `BrowserAccessibility` (issue #307). Faked in tests.
@MainActor
protocol AccessibilityWakeUp: BrowserAccessibility {
    /// Sets `AXEnhancedUserInterface = true` on an application element and returns the AX result.
    func enableEnhancedUserInterface(on application: Element) -> AXError
}

/// What one activation did: the result of `AXManualAccessibility`, and of `AXEnhancedUserInterface` when
/// that was needed.
struct AccessibilityWakeUpResult: Sendable, Equatable {
    let manual: AXError
    let enhanced: AXError?
}

/// Wakes the Accessibility tree of a Chromium or Electron app when it is activated, so it is built before the
/// first search gesture (issue #307). Electron accepts `AXManualAccessibility`. Chromium browsers (Brave,
/// Chrome) reject it (`attributeUnsupported`) but build their tree about 2–3 s after
/// `AXEnhancedUserInterface`, even though they report an error (measured 17.12.2026); only that rejection
/// leads to `AXEnhancedUserInterface`.
///
/// One attempt per PID, whatever the result: activations are frequent, and an app must not pay calls each
/// time. Only a transient failure (permission missing, or an app that does not answer yet because it just
/// launched) is not counted: it gets one delayed retry (`retryDelay`, one-shot timer, no polling) and is tried
/// again on the next activation. Runs only while the search menu can be used. Event-driven.
@MainActor
final class ManualAccessibilityActivator<AX: AccessibilityWakeUp> {
    /// Most PIDs remembered. Reaching it forgets them all.
    static var maximumRememberedPIDs: Int { 32 }
    /// How long a just launched app gets to answer before the one delayed retry.
    static var retryDelay: Duration { .seconds(1) }

    /// PIDs that got one attempt. Read by tests.
    private(set) var attemptedPIDs: Set<pid_t> = []
    /// PIDs that already got their one delayed retry.
    private var retriedPIDs: Set<pid_t> = []
    /// Apps waiting for the one timer shot.
    private var pendingRetries: [(bundleIdentifier: String?, pid: pid_t)] = []

    private let accessibility: AX
    private let ownPID: pid_t
    private let isActive: @MainActor () -> Bool
    private let enablesManualAccessibility: @MainActor (String?, pid_t) -> Bool
    private let timer: any OneShotTimer
    private let report: @MainActor (String?, AccessibilityWakeUpResult) -> Void

    init(
        accessibility: AX,
        ownPID: pid_t = ProcessInfo.processInfo.processIdentifier,
        isActive: @escaping @MainActor () -> Bool,
        enablesManualAccessibility: @escaping @MainActor (String?, pid_t) -> Bool,
        timer: any OneShotTimer = TaskOneShotTimer(),
        report: @escaping @MainActor (String?, AccessibilityWakeUpResult) -> Void = {
            SelectionReadLog.writeActivation(bundleIdentifier: $0, result: $1)
        }
    ) {
        self.accessibility = accessibility
        self.ownPID = ownPID
        self.isActive = isActive
        self.enablesManualAccessibility = enablesManualAccessibility
        self.timer = timer
        self.report = report
    }

    /// One app activation. Returns what was set, or `nil` when no call was made. Reports when
    /// `AXManualAccessibility` was not accepted, so a transient failure is logged again by its retry.
    @discardableResult
    func appDidActivate(bundleIdentifier: String?, pid: pid_t) -> AccessibilityWakeUpResult? {
        guard pid > 0, pid != ownPID, !attemptedPIDs.contains(pid), isActive(),
              enablesManualAccessibility(bundleIdentifier, pid) else { return nil }
        let application = accessibility.applicationElement(pid: pid)
        let manual = accessibility.enableManualAccessibility(on: application)
        let enhanced = manual == .attributeUnsupported ? accessibility.enableEnhancedUserInterface(on: application) : nil
        let result = AccessibilityWakeUpResult(manual: manual, enhanced: enhanced)
        if [manual, enhanced].contains(where: Self.isTransient) {
            scheduleRetry(bundleIdentifier: bundleIdentifier, pid: pid)
        } else {
            if attemptedPIDs.count >= Self.maximumRememberedPIDs {
                attemptedPIDs.removeAll()
            }
            attemptedPIDs.insert(pid)
        }
        if manual != .success {
            report(bundleIdentifier, result)
        }
        return result
    }

    /// Permission not yet granted, or an app that does not answer yet.
    private static func isTransient(_ error: AXError?) -> Bool {
        error == .apiDisabled || error == .cannotComplete
    }

    /// Queues one delayed retry per PID. The timer holds one action and is armed by the first queued entry only;
    /// when it fires, every queued app is retried, so two apps that fail within the delay both get their retry.
    private func scheduleRetry(bundleIdentifier: String?, pid: pid_t) {
        guard !retriedPIDs.contains(pid), !pendingRetries.contains(where: { $0.pid == pid }) else { return }
        pendingRetries.append((bundleIdentifier: bundleIdentifier, pid: pid))
        guard pendingRetries.count == 1 else { return }
        timer.schedule(after: Self.retryDelay) { [weak self] in
            self?.runPendingRetries()
        }
    }

    private func runPendingRetries() {
        let retries = pendingRetries
        pendingRetries.removeAll()
        for retry in retries {
            // Counted when it runs, so a retry that was queued but not yet run is never lost.
            if retriedPIDs.count >= Self.maximumRememberedPIDs {
                retriedPIDs.removeAll()
            }
            retriedPIDs.insert(retry.pid)
            _ = appDidActivate(bundleIdentifier: retry.bundleIdentifier, pid: retry.pid)
        }
    }
}
