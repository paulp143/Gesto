/// Platform seam: the host of the website shown in the frontmost app (issue #109).
///
/// macOS reads it from supported browsers through Accessibility; a later Windows layer through
/// UI Automation. Queried only when the secondary button goes down and only if at least one site
/// is disabled, never in a loop.
@MainActor
public protocol ActiveSiteSource: AnyObject {
    /// Host of the page in the frontmost browser window (no scheme, path, query or title), or
    /// `nil` if the frontmost app is no supported browser or the host cannot be read ("unknown").
    /// Never throws, never stores or logs the URL.
    func currentHost() -> String?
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
}
