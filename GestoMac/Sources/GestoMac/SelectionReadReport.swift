import ApplicationServices
import os

/// A step of a selection read, for the diagnostic log (issue #307).
enum SelectionReadStep: String, Sendable {
    case focusedElement
    case secureField
    case selectedText
    case markerRange
    case markerRangeString
    case parent
    case webAreaSelectedText
    case webAreaMarkerRange
    case webAreaMarkerRangeString
}

/// One failed step and its AX result. `.success` means the value was missing, empty or of another type.
struct SelectionReadAttempt: Sendable, Equatable {
    let step: SelectionReadStep
    let error: AXError
    let isRetry: Bool
}

/// Why one `selectedText()` call found nothing (issue #307). Holds no selected text, by construction:
/// only the app's bundle ID, step names and AX error codes.
struct SelectionReadReport: Sendable, Equatable {
    let bundleIdentifier: String?
    private(set) var attempts: [SelectionReadAttempt] = []
    /// Depth of the first `AXWebArea` above the focused element, `nil` if none was reached.
    var webAreaDepth: Int?
    /// Result of setting `AXManualAccessibility`, `nil` if it was not tried.
    var manualAccessibility: AXError?
    var budgetExhausted = false

    init(bundleIdentifier: String?) {
        self.bundleIdentifier = bundleIdentifier
    }

    mutating func record(_ step: SelectionReadStep, _ error: AXError, isRetry: Bool) {
        attempts.append(SelectionReadAttempt(step: step, error: error, isRetry: isRetry))
    }

    /// One log line, e.g. "app=com.brave.Browser webArea=3 manual=-25205 budgetExhausted=false
    /// steps=selectedText:-25212,markerRange:-25205 retry=focusedElement:-25212".
    var message: String {
        let app = bundleIdentifier ?? "unknown"
        let webArea = webAreaDepth.map(String.init) ?? "none"
        let manual = manualAccessibility.map { String($0.rawValue) } ?? "skipped"
        return "app=\(app) webArea=\(webArea) manual=\(manual) budgetExhausted=\(budgetExhausted) "
            + "steps=\(Self.list(attempts.filter { !$0.isRetry })) retry=\(Self.list(attempts.filter(\.isRetry)))"
    }

    private static func list(_ attempts: [SelectionReadAttempt]) -> String {
        attempts.isEmpty ? "none" : attempts.map { "\($0.step.rawValue):\($0.error.rawValue)" }.joined(separator: ",")
    }
}

/// Writes failed selection reads to the unified log at debug level (issue #307). The message holds only a
/// bundle ID and AX codes, so it is public; debug messages are not persisted by default.
enum SelectionReadLog {
    static let logger = Logger(subsystem: "com.gesto.app", category: "searchMenu")

    static func write(_ report: SelectionReadReport) {
        logger.debug("Selection read failed: \(report.message, privacy: .public)")
    }

    /// A rejected `AXManualAccessibility` on app activation and the `AXEnhancedUserInterface` result (issue #307):
    /// bundle ID and AX codes only.
    static func writeActivation(bundleIdentifier: String?, result: AccessibilityWakeUpResult) {
        let enhanced = result.enhanced.map { String($0.rawValue) } ?? "skipped"
        logger.debug("Accessibility wake-up on activation: app=\(bundleIdentifier ?? "unknown", privacy: .public) manual=\(result.manual.rawValue, privacy: .public) enhanced=\(enhanced, privacy: .public)")
    }
}
