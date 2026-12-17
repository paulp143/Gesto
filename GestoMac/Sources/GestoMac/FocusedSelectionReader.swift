import AppKit
import ApplicationServices

/// Source of the text the user selected in the frontmost app (issue #229). Faked in tests.
@MainActor
protocol SelectedTextSource: AnyObject {
    /// The selected text, or `nil` if there is none, it cannot be read, or the field is a password field.
    func selectedText() -> String?
}

/// Accessibility calls the selection reader needs beyond the site reader's (issue #307). Faked in tests.
@MainActor
protocol SelectionAccessibility: BrowserAccessibility {
    associatedtype TextMarkerRange
    /// `AXSelectedTextMarkerRange` of `element` (web content), opaque.
    func selectedTextMarkerRange(of element: Element) -> TextMarkerRange?
    /// Parameterized `AXStringForTextMarkerRange` of `range`, asked on `element`.
    func string(for range: TextMarkerRange, in element: Element) -> String?
    /// AX result of the most recent call. Only ever logged as a number, never with a value.
    var lastError: AXError { get }
}

/// Reads the selected text of the focused element of the frontmost app through the Accessibility API
/// (issue #229, #307): `kAXSelectedTextAttribute`, or the text-marker range of the focused element, or of
/// the web area above it. The clipboard is never used, and the text is never logged or stored; the only
/// state kept is the set of PIDs that got `AXManualAccessibility`.
///
/// Reads are bounded by `budget`. Secure text fields are never read. Chromium and Electron apps get
/// `AXManualAccessibility` once per process, when a read fails, then the read is retried once; the PID is
/// remembered only when the app accepted the attribute. A failed read is reported without its text
/// (`SelectionReadReport`); a password field is not reported at all.
@MainActor
final class FocusedSelectionReader<AX: SelectionAccessibility>: SelectedTextSource {
    /// Time budget of one `selectedText()` call. One accessibility call can overrun it by at most
    /// `MacBrowserAccessibility.messagingTimeout`.
    static var budget: Duration { .milliseconds(100) }
    /// Most PIDs remembered for `AXManualAccessibility`. Reaching it forgets them all.
    static var maximumRememberedPIDs: Int { 32 }
    /// Most `AXParent` steps from the focused element to a web area.
    static var maximumParentDepth: Int { 16 }
    private static var webAreaRole: String { "AXWebArea" }
    private static var secureSubrole: String { "AXSecureTextField" }
    private static var stopRoles: Set<String> { ["AXWindow", "AXApplication"] }
    /// Results of a subrole read that mean "the element has no subrole", not "the read failed".
    private static var missingSubroleErrors: [AXError] { [.success, .noValue, .attributeUnsupported] }

    /// Result of reading the focused element.
    private enum Outcome {
        case text(String)
        case secure
        case none
    }

    private let accessibility: AX
    private let frontmostApplication: @MainActor () -> (bundleIdentifier: String?, pid: pid_t)?
    private let ownPID: pid_t
    private let enablesManualAccessibility: @MainActor (_ bundleIdentifier: String?, _ pid: pid_t) -> Bool
    private let report: @MainActor (SelectionReadReport) -> Void
    private let now: @MainActor () -> ContinuousClock.Instant
    /// PIDs that accepted `AXManualAccessibility`. Read by tests.
    private(set) var manualAccessibilityPIDs: Set<pid_t> = []

    init(
        accessibility: AX,
        frontmostApplication: @escaping @MainActor () -> (bundleIdentifier: String?, pid: pid_t)? = {
            NSWorkspace.shared.frontmostApplication.map { (bundleIdentifier: $0.bundleIdentifier, pid: $0.processIdentifier) }
        },
        ownPID: pid_t = ProcessInfo.processInfo.processIdentifier,
        enablesManualAccessibility: @escaping @MainActor (_ bundleIdentifier: String?, _ pid: pid_t) -> Bool = { bundleIdentifier, _ in
            bundleIdentifier.flatMap(SupportedBrowser.init(rawValue:))?.enablesManualAccessibility ?? false
        },
        report: @escaping @MainActor (SelectionReadReport) -> Void = { SelectionReadLog.write($0) },
        now: @escaping @MainActor () -> ContinuousClock.Instant = { .now }
    ) {
        self.accessibility = accessibility
        self.frontmostApplication = frontmostApplication
        self.ownPID = ownPID
        self.enablesManualAccessibility = enablesManualAccessibility
        self.report = report
        self.now = now
    }

    func selectedText() -> String? {
        guard let front = frontmostApplication(), front.pid > 0, front.pid != ownPID else { return nil }
        let deadline = now() + Self.budget
        let application = accessibility.applicationElement(pid: front.pid)
        var readReport = SelectionReadReport(bundleIdentifier: front.bundleIdentifier)
        switch readSelection(application: application, deadline: deadline, isRetry: false, report: &readReport) {
        case .text(let text):
            return text
        case .secure:
            // Not even reported: the log must not say that the user was in a password field.
            return nil
        case .none:
            break
        }
        // Chromium and Electron build their tree only on request. Skipped when the budget is spent, so
        // the set call cannot overrun it. The PID is remembered only when the app accepted the attribute.
        if now() < deadline,
           !manualAccessibilityPIDs.contains(front.pid),
           enablesManualAccessibility(front.bundleIdentifier, front.pid) {
            let result = accessibility.enableManualAccessibility(on: application)
            readReport.manualAccessibility = result
            if result == .success {
                if manualAccessibilityPIDs.count >= Self.maximumRememberedPIDs {
                    manualAccessibilityPIDs.removeAll()
                }
                manualAccessibilityPIDs.insert(front.pid)
            }
            // Retried whatever the result: Chromium may build its tree even when it reports an error.
            switch readSelection(application: application, deadline: deadline, isRetry: true, report: &readReport) {
            case .text(let text):
                return text
            case .secure:
                // Not even reported, like a password field found on the first pass.
                return nil
            case .none:
                break
            }
        }
        finish(&readReport, deadline: deadline)
        return nil
    }

    /// Sends the report of a read that found nothing. Never called with a text.
    private func finish(_ readReport: inout SelectionReadReport, deadline: ContinuousClock.Instant) {
        readReport.budgetExhausted = now() >= deadline
        report(readReport)
    }

    /// Focused element → secure check → its selection → parent chain up to the web area. Every
    /// Accessibility call starts only while the budget is left.
    private func readSelection(
        application: AX.Element,
        deadline: ContinuousClock.Instant,
        isRetry: Bool,
        report readReport: inout SelectionReadReport
    ) -> Outcome {
        guard now() < deadline else { return .none }
        guard let focused = accessibility.element(kAXFocusedUIElementAttribute as String, of: application) else {
            readReport.record(.focusedElement, accessibility.lastError, isRetry: isRetry)
            return .none
        }
        guard now() < deadline else { return .none }
        // Password fields never leave this type, not even their selection, and stop every further read.
        let subrole = accessibility.string(kAXSubroleAttribute as String, of: focused)
        if subrole == Self.secureSubrole {
            return .secure
        }
        // A subrole that could not be read (e.g. a timeout) might hide a password field: fail closed.
        if subrole == nil, !Self.missingSubroleErrors.contains(accessibility.lastError) {
            readReport.record(.secureField, accessibility.lastError, isRetry: isRetry)
            return .none
        }
        if let text = selection(of: focused, inWebArea: false, deadline: deadline, isRetry: isRetry, report: &readReport) {
            return .text(text)
        }
        // Chromium often focuses a group inside the page; the selection then lives on the web area above it.
        var current = focused
        for depth in 1...Self.maximumParentDepth {
            guard now() < deadline else { return .none }
            guard let parent = accessibility.element(kAXParentAttribute as String, of: current) else {
                readReport.record(.parent, accessibility.lastError, isRetry: isRetry)
                return .none
            }
            guard now() < deadline else { return .none }
            let role = accessibility.string(kAXRoleAttribute as String, of: parent)
            if role == Self.webAreaRole {
                readReport.webAreaDepth = depth
                guard let text = selection(of: parent, inWebArea: true, deadline: deadline, isRetry: isRetry, report: &readReport) else {
                    return .none
                }
                return .text(text)
            }
            if let role, Self.stopRoles.contains(role) { return .none }
            current = parent
        }
        return .none
    }

    /// `AXSelectedText`, then the text-marker range of one element. `nil` when both give nothing.
    private func selection(
        of element: AX.Element,
        inWebArea: Bool,
        deadline: ContinuousClock.Instant,
        isRetry: Bool,
        report readReport: inout SelectionReadReport
    ) -> String? {
        guard now() < deadline else { return nil }
        if let text = accessibility.string(kAXSelectedTextAttribute as String, of: element), !text.isEmpty {
            return text
        }
        readReport.record(inWebArea ? .webAreaSelectedText : .selectedText, accessibility.lastError, isRetry: isRetry)
        guard now() < deadline else { return nil }
        guard let range = accessibility.selectedTextMarkerRange(of: element) else {
            readReport.record(inWebArea ? .webAreaMarkerRange : .markerRange, accessibility.lastError, isRetry: isRetry)
            return nil
        }
        guard now() < deadline else { return nil }
        if let text = accessibility.string(for: range, in: element), !text.isEmpty {
            return text
        }
        readReport.record(inWebArea ? .webAreaMarkerRangeString : .markerRangeString, accessibility.lastError, isRetry: isRetry)
        return nil
    }
}
