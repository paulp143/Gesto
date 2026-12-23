import AppKit
import ApplicationServices
import Foundation
import GestoCore

/// Browsers whose page host Gesto reads (issue #110). Other apps never get an Accessibility call.
enum SupportedBrowser: String, CaseIterable, Sendable {
    case safari = "com.apple.Safari"
    case chrome = "com.google.Chrome"
    case brave = "com.brave.Browser"

    static var bundleIdentifiers: Set<String> { Set(allCases.map(\.rawValue)) }

    /// `true`: Chromium builds its Accessibility tree only for assistive apps; Gesto sets
    /// `AXManualAccessibility` once per process when a read fails. Switch off here if manual
    /// test #114 shows side effects or no need.
    var enablesManualAccessibility: Bool {
        switch self {
        case .safari: false
        case .chrome, .brave: true
        }
    }

    /// Host of an http(s) page URL (`host(percentEncoded: true)`), `nil` for other schemes or an
    /// empty host. Not normalized; `DisabledSites.contains` does that. Never logs.
    static func pageHost(from url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        guard let host = url.host(percentEncoded: true), !host.isEmpty else { return nil }
        return host
    }

    /// Host (as in `pageHost(from:)`) and percent-encoded path of an http(s) page URL, `nil` under the
    /// same conditions as `pageHost(from:)`. The path is `""` for a URL without one. Query and fragment
    /// are not part of it. Never logs.
    static func page(from url: URL) -> ActivePage? {
        guard let host = pageHost(from: url) else { return nil }
        return ActivePage(host: host, path: url.path(percentEncoded: true))
    }
}

/// The Accessibility calls `BrowserSiteReader` needs. Implemented by `MacBrowserAccessibility`;
/// faked in tests. Every method returns `nil`/empty on any error and never throws.
@MainActor
protocol BrowserAccessibility: AnyObject {
    associatedtype Element
    /// Application element for `pid` with the messaging timeout applied. No IPC.
    func applicationElement(pid: pid_t) -> Element
    /// Element-valued attribute (e.g. `AXFocusedWindow`).
    func element(_ attribute: String, of element: Element) -> Element?
    /// String-valued attribute (e.g. `AXRole`).
    func string(_ attribute: String, of element: Element) -> String?
    /// URL-valued attribute; accepts a CFURL or a CFString holding a URL (e.g. `AXURL`, `AXDocument`).
    func url(_ attribute: String, of element: Element) -> URL?
    /// Up to `limit` children, in Accessibility order.
    func children(of element: Element, limit: Int) -> [Element]
    /// Sets `AXManualAccessibility = true` on an application element and returns the AX result.
    func enableManualAccessibility(on application: Element) -> AXError
}

/// macOS `ActiveSiteSource`: reads the host of the frontmost Safari, Chrome or Brave window via
/// Accessibility (issue #110). Only the host leaves this type through `currentHost()`; the path
/// leaves it only through `currentPage()`, which the gate calls only while an active link entry
/// exists. Nothing is stored except the PIDs that got `AXManualAccessibility` and the PID of a
/// browser that did not answer in time, and nothing is logged.
///
/// It runs synchronously, so it must stay short: every Accessibility call starts only while the
/// budget is left, and one call can still take up to `MacBrowserAccessibility.messagingTimeout`.
/// The worst case of one `currentHost()` or `currentPage()` is therefore `budget` plus one
/// messaging timeout (60 ms).
/// A browser that spent the whole budget is not read again for `unresponsiveBackoff`, so a hung
/// browser cannot stall every right-button press.
@MainActor
final class BrowserSiteReader<AX: BrowserAccessibility>: ActiveSiteSource {
    /// Time after which `currentHost()` starts no further Accessibility call.
    static var budget: Duration { .milliseconds(40) }
    /// How long a PID whose read spent the whole budget is not read again (checked by a single
    /// clock comparison, no timer).
    static var unresponsiveBackoff: Duration { .seconds(1) }
    /// Breadth-first search limits for the web area fallback.
    static var maximumVisitedNodes: Int { 120 }
    static var maximumDepth: Int { 10 }
    static var maximumChildrenPerNode: Int { 32 }
    /// PIDs remembered before the set is cleared (bounded memory; PID reuse only means fail-open).
    static var maximumRememberedPIDs: Int { 32 }

    /// Role of the element that holds the page URL (no SDK constant).
    private static var webAreaRole: String { "AXWebArea" }

    private let accessibility: AX
    private let frontmostApplication: @MainActor () -> (bundleIdentifier: String, pid: pid_t)?
    private let enablesManualAccessibility: @MainActor (SupportedBrowser) -> Bool
    private let now: @MainActor () -> ContinuousClock.Instant

    /// PIDs on which `AXManualAccessibility` was set. Read by tests.
    private(set) var manualAccessibilityPIDs: Set<pid_t> = []

    /// The last PID whose read spent the whole budget, and until when it is not read again.
    private var unresponsive: (pid: pid_t, until: ContinuousClock.Instant)?

    init(
        accessibility: AX,
        frontmostApplication: @escaping @MainActor () -> (bundleIdentifier: String, pid: pid_t)? = {
            guard let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier else { return nil }
            return (id, app.processIdentifier)
        },
        enablesManualAccessibility: @escaping @MainActor (SupportedBrowser) -> Bool = { $0.enablesManualAccessibility },
        now: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.accessibility = accessibility
        self.frontmostApplication = frontmostApplication
        self.enablesManualAccessibility = enablesManualAccessibility
        self.now = now
    }

    func currentHost() -> String? {
        read(SupportedBrowser.pageHost(from:))
    }

    func currentPage() -> ActivePage? {
        read(SupportedBrowser.page(from:))
    }

    /// The shared read behind `currentHost()` and `currentPage()`: the same Accessibility calls, the same
    /// budget, Chromium retry and backoff. `extract` turns the page URL into the value that leaves
    /// this type.
    private func read<Value>(_ extract: (URL) -> Value?) -> Value? {
        guard let front = frontmostApplication(), front.pid > 0,
              let browser = SupportedBrowser(rawValue: front.bundleIdentifier) else { return nil }
        if let unresponsive, unresponsive.pid == front.pid, now() < unresponsive.until { return nil }

        let deadline = now() + Self.budget
        let application = accessibility.applicationElement(pid: front.pid)
        var value = readValue(application: application, deadline: deadline, extract: extract)
        // Chromium builds its tree only on request. Skipped when the budget is already spent, so the
        // attribute call itself cannot overrun it, and the PID is marked only once the call was made.
        if value == nil, now() < deadline, enablesManualAccessibility(browser),
           !manualAccessibilityPIDs.contains(front.pid) {
            if manualAccessibilityPIDs.count >= Self.maximumRememberedPIDs {
                manualAccessibilityPIDs.removeAll()
            }
            // The PID is marked whatever the result: this runs on every trigger press, and a browser that
            // rejects the attribute must not pay a set call and a second search each time (#307).
            _ = accessibility.enableManualAccessibility(on: application)
            manualAccessibilityPIDs.insert(front.pid)
            value = readValue(application: application, deadline: deadline, extract: extract)
        }
        if value == nil, now() >= deadline {
            unresponsive = (front.pid, now() + Self.unresponsiveBackoff)
        }
        return value
    }

    /// Cheap path (focused window's document), then breadth-first search for the web area's URL.
    /// Never reads the children of a web area, so no page content is touched.
    private func readValue<Value>(
        application: AX.Element,
        deadline: ContinuousClock.Instant,
        extract: (URL) -> Value?
    ) -> Value? {
        guard now() < deadline,
              let window = accessibility.element(kAXFocusedWindowAttribute as String, of: application) else { return nil }
        if now() < deadline,
           let url = accessibility.url(kAXDocumentAttribute as String, of: window),
           let value = extract(url) {
            return value
        }

        var queue: [(element: AX.Element, depth: Int)] = [(window, 0)]
        var head = 0
        var visited = 0
        while head < queue.count, visited < Self.maximumVisitedNodes, now() < deadline {
            let (node, depth) = queue[head]
            head += 1
            visited += 1
            if accessibility.string(kAXRoleAttribute as String, of: node) == Self.webAreaRole {
                if now() < deadline,
                   let url = accessibility.url(kAXURLAttribute as String, of: node),
                   let value = extract(url) {
                    return value
                }
                continue
            }
            if depth < Self.maximumDepth, now() < deadline {
                for child in accessibility.children(of: node, limit: Self.maximumChildrenPerNode) {
                    queue.append((child, depth + 1))
                }
            }
        }
        return nil
    }
}

/// Real Accessibility calls for `BrowserSiteReader`. Sets the messaging timeout on every element it
/// hands out, so a hung browser blocks the caller at most `messagingTimeout` per message.
///
/// The forced casts below (`as!`) each follow an exact `CFGetTypeID` check. Do not replace them with
/// `as?`: for Core Foundation types it always succeeds and would hide a wrong type.
@MainActor
final class MacBrowserAccessibility: SelectionAccessibility, AccessibilityWakeUp {
    typealias Element = AXUIElement
    typealias TextMarkerRange = CFTypeRef

    /// Per-message timeout in seconds (`AXUIElementSetMessagingTimeout`). One call can overrun
    /// `BrowserSiteReader.budget` by at most this much.
    static let messagingTimeout: Float = 0.02
    /// Undocumented Chromium attribute that turns on its Accessibility tree.
    private static let manualAccessibilityAttribute = "AXManualAccessibility"
    /// Attribute that makes Chromium browsers build their Accessibility tree when they reject
    /// `AXManualAccessibility` (issue #307). Brave reports -25208 yet builds the tree about 2–3 s later.
    private static let enhancedUserInterfaceAttribute = "AXEnhancedUserInterface"
    /// Text-marker attributes of WebKit and Chromium web content (no SDK constant before macOS 26).
    private static let selectedTextMarkerRangeAttribute = "AXSelectedTextMarkerRange"
    private static let stringForTextMarkerRangeAttribute = "AXStringForTextMarkerRange"
    /// Result of the most recent Accessibility call made by this object, for the diagnostic log (#307).
    private(set) var lastError: AXError = .success

    func applicationElement(pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
        return element
    }

    func element(_ attribute: String, of element: AXUIElement) -> AXUIElement? {
        guard let value = copyValue(attribute, of: element),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let child = value as! AXUIElement
        AXUIElementSetMessagingTimeout(child, Self.messagingTimeout)
        return child
    }

    func string(_ attribute: String, of element: AXUIElement) -> String? {
        guard let value = copyValue(attribute, of: element),
              CFGetTypeID(value) == CFStringGetTypeID() else { return nil }
        return (value as! CFString) as String
    }

    func url(_ attribute: String, of element: AXUIElement) -> URL? {
        guard let value = copyValue(attribute, of: element) else { return nil }
        if CFGetTypeID(value) == CFURLGetTypeID() {
            return (value as! CFURL) as URL
        }
        if CFGetTypeID(value) == CFStringGetTypeID() {
            return URL(string: value as! String)
        }
        return nil
    }

    func children(of element: AXUIElement, limit: Int) -> [AXUIElement] {
        var values: CFArray?
        lastError = AXUIElementCopyAttributeValues(element, kAXChildrenAttribute as CFString, 0, limit, &values)
        guard lastError == .success, let array = values as? [AnyObject] else { return [] }
        return array.compactMap { item in
            guard CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
            let child = item as! AXUIElement
            AXUIElementSetMessagingTimeout(child, Self.messagingTimeout)
            return child
        }
    }

    func enableManualAccessibility(on application: AXUIElement) -> AXError {
        lastError = AXUIElementSetAttributeValue(application, Self.manualAccessibilityAttribute as CFString, kCFBooleanTrue)
        return lastError
    }

    func enableEnhancedUserInterface(on application: AXUIElement) -> AXError {
        lastError = AXUIElementSetAttributeValue(application, Self.enhancedUserInterfaceAttribute as CFString, kCFBooleanTrue)
        return lastError
    }

    func selectedTextMarkerRange(of element: AXUIElement) -> CFTypeRef? {
        guard let value = copyValue(Self.selectedTextMarkerRangeAttribute, of: element),
              CFGetTypeID(value) == AXTextMarkerRangeGetTypeID() else { return nil }
        return value
    }

    func string(for range: CFTypeRef, in element: AXUIElement) -> String? {
        var value: CFTypeRef?
        lastError = AXUIElementCopyParameterizedAttributeValue(
            element, Self.stringForTextMarkerRangeAttribute as CFString, range, &value
        )
        guard lastError == .success, let value, CFGetTypeID(value) == CFStringGetTypeID() else { return nil }
        return (value as! CFString) as String
    }

    private func copyValue(_ attribute: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        lastError = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard lastError == .success else { return nil }
        return value
    }
}
