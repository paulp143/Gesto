import Testing
@testable import GestoCore

@MainActor
private final class FakeActiveSiteSource: ActiveSiteSource {
    var host: String?
    private(set) var queryCount = 0

    init(host: String?) {
        self.host = host
    }

    func currentHost() -> String? {
        queryCount += 1
        return host
    }
}

@MainActor
@Suite("ActiveSiteGate")
struct ActiveSiteGateTests {
    private let sites: Set<String> = ["example.com"]

    @Test("an unknown site allows gestures")
    func unknownSiteAllowsGestures() {
        #expect(ActiveSiteGate.gesturesAllowed(host: nil, disabledSites: sites))
    }

    @Test("a disabled host disallows gestures", arguments: ["example.com", "www.example.com"])
    func blockedHostDisallowsGestures(_ host: String) {
        #expect(!ActiveSiteGate.gesturesAllowed(host: host, disabledSites: sites))
    }

    @Test("an allowed host allows gestures")
    func allowedHostAllowsGestures() {
        #expect(ActiveSiteGate.gesturesAllowed(host: "other.com", disabledSites: sites))
    }

    @Test("a subdomain of a disabled host disallows gestures")
    func subdomainOfBlockedHostDisallows() {
        #expect(!ActiveSiteGate.gesturesAllowed(host: "docs.example.com", disabledSites: sites))
    }

    @Test("a host that does not normalize fails open")
    func unnormalizableHostFailsOpen() {
        #expect(ActiveSiteGate.gesturesAllowed(host: "m%C3%BCnchen.de", disabledSites: sites))
    }

    @Test("the source is not queried without disabled sites")
    func sourceIsNotQueriedWithoutDisabledSites() {
        let source = FakeActiveSiteSource(host: "example.com")
        #expect(ActiveSiteGate.gesturesAllowed(source: source, disabledSites: []))
        #expect(source.queryCount == 0)
    }

    @Test("the source is queried once with disabled sites")
    func sourceIsQueriedOnceWithDisabledSites() {
        let blocked = FakeActiveSiteSource(host: "example.com")
        #expect(!ActiveSiteGate.gesturesAllowed(source: blocked, disabledSites: sites))
        #expect(blocked.queryCount == 1)

        let unknown = FakeActiveSiteSource(host: nil)
        #expect(ActiveSiteGate.gesturesAllowed(source: unknown, disabledSites: sites))
        #expect(unknown.queryCount == 1)

        let subdomain = FakeActiveSiteSource(host: "docs.example.com")
        #expect(!ActiveSiteGate.gesturesAllowed(source: subdomain, disabledSites: sites))
    }
}

/// Counts host and page reads separately, so tests can prove which read happens.
@MainActor
private final class FakePageSource: ActiveSiteSource {
    var host: String?
    var path: String?
    private(set) var hostReadCount = 0
    private(set) var pageReadCount = 0

    init(host: String?, path: String? = nil) {
        self.host = host
        self.path = path
    }

    func currentHost() -> String? {
        hostReadCount += 1
        return host
    }

    func currentPage() -> ActivePage? {
        pageReadCount += 1
        return host.map { ActivePage(host: $0, path: path) }
    }
}

@MainActor
@Suite("ActiveSiteGate links")
struct ActiveSiteGateLinkTests {
    private let sites: Set<String> = ["example.com"]
    private let links = BlockedLinks([BlockedSite(host: "youtube.com", path: "/watch")!])

    @Test("an unknown page allows gestures")
    func unknownPage() {
        #expect(ActiveSiteGate.gesturesAllowed(page: nil, disabledSites: sites, disabledLinks: links))
    }

    @Test("a covered domain disallows gestures with or without a path")
    func domainBlocks() {
        #expect(!ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "docs.example.com", path: nil), disabledSites: sites, disabledLinks: links))
        #expect(!ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "example.com", path: "/a"), disabledSites: sites, disabledLinks: links))
    }

    @Test("a covered link disallows gestures")
    func linkBlocks() {
        let page = ActivePage(host: "www.youtube.com", path: "/watch/x")
        #expect(!ActiveSiteGate.gesturesAllowed(page: page, disabledSites: [], disabledLinks: links))
    }

    @Test("other paths, the root and an unknown path allow gestures")
    func otherPagesAllow() {
        #expect(ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "youtube.com", path: "/feed"), disabledSites: [], disabledLinks: links))
        #expect(ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "youtube.com", path: ""), disabledSites: [], disabledLinks: links))
        #expect(ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "youtube.com", path: nil), disabledSites: [], disabledLinks: links))
        #expect(ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "music.youtube.com", path: "/watch"), disabledSites: [], disabledLinks: links))
    }

    @Test("without sites and links nothing is read")
    func nothingConfigured() {
        let source = FakePageSource(host: "example.com", path: "/a")
        #expect(ActiveSiteGate.gesturesAllowed(source: source, disabledSites: [], disabledLinks: .none))
        #expect(source.hostReadCount == 0)
        #expect(source.pageReadCount == 0)
    }

    @Test("with domains only exactly one host read happens and no page read")
    func domainsOnlyReadsHost() {
        let source = FakePageSource(host: "example.com", path: "/a")
        #expect(!ActiveSiteGate.gesturesAllowed(source: source, disabledSites: sites, disabledLinks: .none))
        #expect(source.hostReadCount == 1)
        #expect(source.pageReadCount == 0)
    }

    @Test("with links only exactly one page read happens and no host read")
    func linksOnlyReadsPage() {
        let source = FakePageSource(host: "youtube.com", path: "/watch/abc")
        #expect(!ActiveSiteGate.gesturesAllowed(source: source, disabledSites: [], disabledLinks: links))
        #expect(source.pageReadCount == 1)
        #expect(source.hostReadCount == 0)

        source.path = "/feed"
        #expect(ActiveSiteGate.gesturesAllowed(source: source, disabledSites: [], disabledLinks: links))
        #expect(source.pageReadCount == 2)
    }

    @Test("with domains and links one page read decides both")
    func domainsAndLinks() {
        let domain = FakePageSource(host: "example.com", path: nil)
        #expect(!ActiveSiteGate.gesturesAllowed(source: domain, disabledSites: sites, disabledLinks: links))
        #expect(domain.pageReadCount == 1)
        #expect(domain.hostReadCount == 0)

        let link = FakePageSource(host: "youtube.com", path: "/watch")
        #expect(!ActiveSiteGate.gesturesAllowed(source: link, disabledSites: sites, disabledLinks: links))
        #expect(link.pageReadCount == 1)
    }

    @Test("a failed read allows gestures")
    func failedReadAllows() {
        let source = FakePageSource(host: nil)
        #expect(ActiveSiteGate.gesturesAllowed(source: source, disabledSites: sites, disabledLinks: links))
    }

    @Test("a source that only knows the host reports a page without a path")
    func defaultPageHasNoPath() {
        let source = FakeActiveSiteSource(host: "example.com")
        #expect(source.currentPage() == ActivePage(host: "example.com", path: nil))
        #expect(FakeActiveSiteSource(host: nil).currentPage() == nil)
    }

@Suite("ActiveSiteGate page forms")
struct ActiveSitePageFormTests {
    private let links = BlockedLinks([BlockedSite(host: "youtube.com", path: "/watch")!])

    @Test("uppercase hosts, a trailing dot and a raw query still match")
    func normalizedBeforeMatching() {
        #expect(!ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "WWW.YouTube.com.", path: "/watch?v=1"), disabledSites: [], disabledLinks: links))
    }

    @Test("a host that does not normalize allows gestures, also with links")
    func unnormalizableHost() {
        #expect(ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "not a host", path: "/watch"), disabledSites: [], disabledLinks: links))
    }

    @Test("the root path allows gestures even with a link on that host")
    func rootPath() {
        #expect(ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "youtube.com", path: ""), disabledSites: [], disabledLinks: links))
        #expect(ActiveSiteGate.gesturesAllowed(page: ActivePage(host: "youtube.com", path: "/"), disabledSites: [], disabledLinks: links))
    }
}
}
