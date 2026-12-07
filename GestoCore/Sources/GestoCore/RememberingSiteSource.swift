/// Site source for the statistics (issue #215): forwards to the block-list gate's source and keeps the
/// host it last read, so the recorder can use it without a second Accessibility read.
///
/// The host is remembered only from reads the gate already makes; `forget()` clears it on every
/// trigger press, so a stale host never leaks into the next gesture.
@MainActor
public final class RememberingSiteSource: ActiveSiteSource {
    /// Host of the last read, `nil` after `forget()` or when the last read found no host.
    public private(set) var lastHost: String?

    private let source: any ActiveSiteSource

    public init(wrapping source: any ActiveSiteSource) {
        self.source = source
    }

    public func currentHost() -> String? {
        let host = source.currentHost()
        lastHost = host
        return host
    }

    public func currentPage() -> ActivePage? {
        let page = source.currentPage()
        lastHost = page?.host
        return page
    }

    /// Clears the remembered host. Called on every trigger press.
    public func forget() {
        lastHost = nil
    }
}
