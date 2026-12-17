import AppKit
import ApplicationServices

/// Source of the text the user selected in the frontmost app (issue #229). Faked in tests.
@MainActor
protocol SelectedTextSource: AnyObject {
    /// The selected text, or `nil` if there is none, it cannot be read, or the field is a password field.
    func selectedText() -> String?
}

/// Reads `kAXSelectedTextAttribute` of the focused element of the frontmost app through the
/// Accessibility API (issue #229). The clipboard is never used, and the text is never logged or stored;
/// the only state kept is the set of PIDs that got `AXManualAccessibility`.
///
/// Reads are bounded by `budget`. Secure text fields are never read. Chromium browsers get
/// `AXManualAccessibility` once per process, when a read fails, then the read is retried once.
@MainActor
final class FocusedSelectionReader<AX: BrowserAccessibility>: SelectedTextSource {
    /// Time budget of one `selectedText()` call. One accessibility call can overrun it by at most
    /// `MacBrowserAccessibility.messagingTimeout`.
    static var budget: Duration { .milliseconds(100) }
    /// Most PIDs remembered for `AXManualAccessibility`. Reaching it forgets them all.
    static var maximumRememberedPIDs: Int { 32 }

    private let accessibility: AX
    private let frontmostApplication: @MainActor () -> (bundleIdentifier: String?, pid: pid_t)?
    private let ownPID: pid_t
    private let enablesManualAccessibility: @MainActor (SupportedBrowser) -> Bool
    private let now: @MainActor () -> ContinuousClock.Instant
    /// PIDs on which `AXManualAccessibility` was set. Read by tests.
    private(set) var manualAccessibilityPIDs: Set<pid_t> = []

    init(
        accessibility: AX,
        frontmostApplication: @escaping @MainActor () -> (bundleIdentifier: String?, pid: pid_t)? = {
            NSWorkspace.shared.frontmostApplication.map { (bundleIdentifier: $0.bundleIdentifier, pid: $0.processIdentifier) }
        },
        ownPID: pid_t = ProcessInfo.processInfo.processIdentifier,
        enablesManualAccessibility: @escaping @MainActor (SupportedBrowser) -> Bool = { $0.enablesManualAccessibility },
        now: @escaping @MainActor () -> ContinuousClock.Instant = { .now }
    ) {
        self.accessibility = accessibility
        self.frontmostApplication = frontmostApplication
        self.ownPID = ownPID
        self.enablesManualAccessibility = enablesManualAccessibility
        self.now = now
    }

    func selectedText() -> String? {
        guard let front = frontmostApplication(), front.pid > 0, front.pid != ownPID else { return nil }
        let deadline = now() + Self.budget
        let application = accessibility.applicationElement(pid: front.pid)
        if let text = readSelection(application: application, deadline: deadline) {
            return text
        }
        guard now() < deadline,
              let browser = front.bundleIdentifier.flatMap(SupportedBrowser.init(rawValue:)),
              enablesManualAccessibility(browser),
              !manualAccessibilityPIDs.contains(front.pid) else { return nil }
        if manualAccessibilityPIDs.count >= Self.maximumRememberedPIDs {
            manualAccessibilityPIDs.removeAll()
        }
        _ = accessibility.enableManualAccessibility(on: application)
        manualAccessibilityPIDs.insert(front.pid)
        return readSelection(application: application, deadline: deadline)
    }

    /// Focused element → secure check → selected text. Every step checks the deadline first.
    private func readSelection(application: AX.Element, deadline: ContinuousClock.Instant) -> String? {
        guard now() < deadline,
              let focused = accessibility.element(kAXFocusedUIElementAttribute as String, of: application),
              now() < deadline else { return nil }
        // Password fields never leave this type, not even their selection.
        if accessibility.string(kAXSubroleAttribute as String, of: focused) == "AXSecureTextField" { return nil }
        guard now() < deadline,
              let text = accessibility.string(kAXSelectedTextAttribute as String, of: focused),
              !text.isEmpty else { return nil }
        return text
    }
}
