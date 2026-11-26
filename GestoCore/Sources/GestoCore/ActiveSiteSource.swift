/// Platform seam: the host of the website shown in the frontmost app (issue #109).
///
/// macOS reads it from supported browsers through Accessibility; a later Windows layer through
/// UI Automation. Queried only when the secondary button goes down and only if at least one site
/// is disabled, never in a loop. The path of the page is read through `currentPage()` only while
/// at least one active link entry exists.
@MainActor
public protocol ActiveSiteSource: AnyObject {
    /// Host of the page in the frontmost browser window (no scheme, path, query or title), or
    /// `nil` if the frontmost app is no supported browser or the host cannot be read ("unknown").
    /// Never throws, never stores or logs the URL.
    func currentHost() -> String?

    /// Host and path of the page in the frontmost browser window, or `nil` under the same conditions
    /// as `currentHost()`. Queried only while at least one active link entry exists. The default
    /// reports the host without a path, so a source that cannot read paths never blocks a link
    /// (fail-open). Never throws, never stores or logs the URL.
    func currentPage() -> ActivePage?
}

extension ActiveSiteSource {
    public func currentPage() -> ActivePage? {
        currentHost().map { ActivePage(host: $0, path: nil) }
    }
}

/// Host and path of the page in the frontmost browser. Transient: never stored or logged.
public struct ActivePage: Sendable, Equatable {
    public let host: String
    /// Path as reported by the browser (percent-encoded), `""` for the root, `nil` if unknown.
    public let path: String?

    public init(host: String, path: String?) {
        self.host = host
        self.path = path
    }
}

/// Pure rule: may a gesture start on the current website? (issue #109). Fail-open: an unknown site
/// allows gestures, so a failed read never takes gestures away.
public enum ActiveSiteGate {
    /// `true` for `nil` (unknown site) and for hosts not covered by `disabledSites`
    /// (`DisabledSites.contains`); `false` for a disabled host or one of its subdomains.
    public static func gesturesAllowed(host: String?, disabledSites: Set<String>) -> Bool {
        guard let host else { return true }
        return !DisabledSites.contains(host: host, in: disabledSites)
    }

    /// Same rule, but queries `source` only if `disabledSites` is non-empty, so a user without
    /// disabled sites never pays for an Accessibility read. Entry point for the event tap (#111).
    @MainActor
    public static func gesturesAllowed(source: any ActiveSiteSource, disabledSites: Set<String>) -> Bool {
        guard !disabledSites.isEmpty else { return true }
        return gesturesAllowed(host: source.currentHost(), disabledSites: disabledSites)
    }

    /// Rule for domains and links. `true` for `nil` (unknown page, fail-open); `false` if the host is
    /// covered by `disabledSites`, or if `path` is known and covered by `disabledLinks`.
    public static func gesturesAllowed(page: ActivePage?, disabledSites: Set<String>, disabledLinks: BlockedLinks) -> Bool {
        guard let page, let candidate = DisabledSites.normalized(page.host) else { return true }
        if DisabledSites.contains(candidate: candidate, in: disabledSites) { return false }
        if let path = page.path, disabledLinks.contains(normalizedHost: candidate.host, path: path) { return false }
        return true
    }

    /// Same rule, but without links it is exactly `gesturesAllowed(source:disabledSites:)` (a host
    /// read only if sites are disabled, none otherwise), so a user without links never pays for a
    /// path read. With links, one `currentPage()` read decides domains and links.
    @MainActor
    public static func gesturesAllowed(source: any ActiveSiteSource, disabledSites: Set<String>, disabledLinks: BlockedLinks) -> Bool {
        if disabledLinks.isEmpty { return gesturesAllowed(source: source, disabledSites: disabledSites) }
        return gesturesAllowed(page: source.currentPage(), disabledSites: disabledSites, disabledLinks: disabledLinks)
    }
}
