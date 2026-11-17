import Foundation
import GestoCore

/// Browsers whose page host Gesto reads (issue #110). Other apps never get an Accessibility call.
enum SupportedBrowser: String, CaseIterable, Sendable {
    case safari = "com.apple.Safari"
    case chrome = "com.google.Chrome"
    case brave = "com.brave.Browser"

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
    /// Sets `AXManualAccessibility = true` on an application element. Errors are ignored.
    func enableManualAccessibility(on application: Element)
}
