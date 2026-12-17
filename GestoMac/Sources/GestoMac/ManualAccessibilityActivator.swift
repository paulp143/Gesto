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
/// Chrome) reject it but build their tree about 2–3 s after `AXEnhancedUserInterface`, even though they report
/// an error (measured 17.12.2026). One attempt per PID, whatever the result: activations are frequent, and an
/// app must not pay calls each time. Runs only while the search menu can be used. Event-driven, no polling,
/// no timer.
@MainActor
final class ManualAccessibilityActivator<AX: AccessibilityWakeUp> {
    /// Most PIDs remembered. Reaching it forgets them all.
    static var maximumRememberedPIDs: Int { 32 }

    /// PIDs that got one attempt. Read by tests.
    private(set) var attemptedPIDs: Set<pid_t> = []

    private let accessibility: AX
    private let ownPID: pid_t
    private let isActive: @MainActor () -> Bool
    private let enablesManualAccessibility: @MainActor (String?, pid_t) -> Bool
    private let report: @MainActor (String?, AccessibilityWakeUpResult) -> Void

    init(
        accessibility: AX,
        ownPID: pid_t = ProcessInfo.processInfo.processIdentifier,
        isActive: @escaping @MainActor () -> Bool,
        enablesManualAccessibility: @escaping @MainActor (String?, pid_t) -> Bool,
        report: @escaping @MainActor (String?, AccessibilityWakeUpResult) -> Void = {
            SelectionReadLog.writeActivation(bundleIdentifier: $0, result: $1)
        }
    ) {
        self.accessibility = accessibility
        self.ownPID = ownPID
        self.isActive = isActive
        self.enablesManualAccessibility = enablesManualAccessibility
        self.report = report
    }

    /// One app activation. Returns what was set, or `nil` when no call was made. Reports only when
    /// `AXManualAccessibility` was rejected.
    @discardableResult
    func appDidActivate(bundleIdentifier: String?, pid: pid_t) -> AccessibilityWakeUpResult? {
        guard pid > 0, pid != ownPID, !attemptedPIDs.contains(pid), isActive(),
              enablesManualAccessibility(bundleIdentifier, pid) else { return nil }
        if attemptedPIDs.count >= Self.maximumRememberedPIDs {
            attemptedPIDs.removeAll()
        }
        attemptedPIDs.insert(pid)
        let application = accessibility.applicationElement(pid: pid)
        let manual = accessibility.enableManualAccessibility(on: application)
        guard manual != .success else {
            return AccessibilityWakeUpResult(manual: manual, enhanced: nil)
        }
        let result = AccessibilityWakeUpResult(
            manual: manual,
            enhanced: accessibility.enableEnhancedUserInterface(on: application)
        )
        report(bundleIdentifier, result)
        return result
    }
}
