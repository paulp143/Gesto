import Testing
@testable import GestoCore

/// Counts its reads, so tests can prove when the Accessibility read happens.
@MainActor
private final class FakeActiveSiteSource: ActiveSiteSource {
    var host: String?
    private(set) var readCount = 0

    init(host: String?) {
        self.host = host
    }

    func currentHost() -> String? {
        readCount += 1
        return host
    }
}

@MainActor
@Suite("Gesture block state")
struct GestureBlockStateTests {
    private func app(_ identifier: String) -> LauncherApp {
        LauncherApp(bundleIdentifier: identifier, name: identifier)!
    }

    @Test("unblocked allows without reading the source")
    func unblockedAllowsWithoutRead() {
        let source = FakeActiveSiteSource(host: "example.com")
        #expect(GestureBlockState.unblocked.allowsGesture(siteSource: source) == true)
        #expect(source.readCount == 0)
    }

    @Test("nil source allows")
    func nilSourceAllows() {
        let state = GestureBlockState(sitesToCheck: ["example.com"])
        #expect(state.allowsGesture(siteSource: nil) == true)
    }

    @Test("disabled app denies without a source")
    func disabledAppDeniesWithNilSource() {
        let state = GestureBlockState(isFrontmostAppDisabled: true)
        #expect(state.allowsGesture(siteSource: nil) == false)
    }

    @Test("disabled app denies without reading the source")
    func disabledAppDeniesWithoutRead() {
        let source = FakeActiveSiteSource(host: "example.com")
        let state = GestureBlockState(isFrontmostAppDisabled: true, sitesToCheck: ["example.com"])
        #expect(state.allowsGesture(siteSource: source) == false)
        #expect(source.readCount == 0)
    }

    @Test(
        "disabled host and its subdomains deny, with one read each",
        arguments: ["example.com", "docs.example.com", "www.Example.com"]
    )
    func disabledHostDenies(_ host: String) {
        let source = FakeActiveSiteSource(host: host)
        let state = GestureBlockState(sitesToCheck: ["example.com"])
        #expect(state.allowsGesture(siteSource: source) == false)
        #expect(source.readCount == 1)
    }

    @Test("other host allows")
    func otherHostAllows() {
        let source = FakeActiveSiteSource(host: "notexample.com")
        let state = GestureBlockState(sitesToCheck: ["example.com"])
        #expect(state.allowsGesture(siteSource: source) == true)
    }

    @Test("unknown host allows, with one read")
    func unknownHostAllows() {
        let source = FakeActiveSiteSource(host: nil)
        let state = GestureBlockState(sitesToCheck: ["example.com"])
        #expect(state.allowsGesture(siteSource: source) == true)
        #expect(source.readCount == 1)
    }

    @Test("empty sites never read")
    func emptySitesNeverRead() {
        let source = FakeActiveSiteSource(host: "example.com")
        #expect(GestureBlockState().allowsGesture(siteSource: source) == true)
        #expect(source.readCount == 0)
    }

    @Test("frontmost app matches case-insensitively")
    func blockStateMatchesFrontmostCaseInsensitive() {
        var settings = GestoSettings()
        settings.disableApp(app("com.a"), reservedBundleIdentifiers: [])
        let state = settings.gestureBlockState(frontmostBundleIdentifier: "COM.A", frontmostShowsWebsites: false)
        #expect(state.isFrontmostAppDisabled == true)
    }

    @Test("nil frontmost blocks no app")
    func blockStateNilFrontmost() {
        var settings = GestoSettings()
        settings.disableApp(app("com.a"), reservedBundleIdentifiers: [])
        let state = settings.gestureBlockState(frontmostBundleIdentifier: nil, frontmostShowsWebsites: false)
        #expect(state.isFrontmostAppDisabled == false)
    }

    @Test("sites are checked only for browsers")
    func blockStateSitesOnlyForBrowsers() {
        var settings = GestoSettings()
        settings.disableSite("example.com")
        #expect(settings.gestureBlockState(frontmostBundleIdentifier: nil, frontmostShowsWebsites: false).sitesToCheck.isEmpty)
        #expect(settings.gestureBlockState(frontmostBundleIdentifier: nil, frontmostShowsWebsites: true).sitesToCheck == ["example.com"])
    }

    @Test("unreadable current site changes nothing", arguments: [nil, "", "https://x"])
    func disableCurrentSiteUnreadable(_ host: String?) {
        var settings = GestoSettings()
        #expect(settings.disableCurrentSite(host: host) == .unreadable)
        #expect(settings.disabledSites.isEmpty)
    }

    @Test("current site is normalized before it is stored")
    func disableCurrentSiteNormalizes() {
        var settings = GestoSettings()
        #expect(settings.disableCurrentSite(host: "WWW.Example.com.") == .added(host: "example.com"))
        #expect(settings.disabledSites == ["example.com"])
    }

    @Test("a subdomain of a disabled site is already covered")
    func disableCurrentSiteCoveredBySubdomainRule() {
        var settings = GestoSettings(disabledSites: ["example.com"])
        #expect(settings.disableCurrentSite(host: "docs.example.com") == .alreadyCovered(host: "docs.example.com"))
        #expect(settings.disabledSites == ["example.com"])
    }

    @Test("disabling the same site twice reports it as covered")
    func disableCurrentSiteTwice() {
        var settings = GestoSettings()
        settings.disableCurrentSite(host: "example.com")
        #expect(settings.disableCurrentSite(host: "example.com") == .alreadyCovered(host: "example.com"))
    }
}

@Suite("Blocked site entries")
struct BlockedSiteEntriesTests {
    private func site(_ host: String, _ path: String? = nil) -> BlockedSite {
        BlockedSite(host: host, path: path)!
    }

    private func make(_ entries: [(String, String?, Bool)]) -> GestoSettings {
        GestoSettings(blockedSites: entries.map { BlockedSiteEntry(site: site($0.0, $0.1), isPaused: $0.2) })
    }

    @Test("a paused identical link under an active domain is resumed, not reported as covered")
    func pausedLinkUnderActiveDomainResumes() {
        var settings = make([("a.com", nil, false), ("a.com", "/x", true)])
        #expect(settings.addSite(site("a.com", "/x")) == .resumed(site("a.com", "/x")))
        #expect(settings.blockedSites.map(\.isPaused) == [false, false])
    }

    @Test("a paused domain with an active link on it is resumed by adding the domain")
    func pausedDomainWithActiveLinkResumes() {
        var settings = make([("a.com", nil, true), ("a.com", "/x", false)])
        #expect(settings.addSite(site("a.com")) == .resumed(site("a.com")))
    }

    @Test("a full list refuses new entries but still resumes and reports covered ones")
    func limitReached() {
        var settings = GestoSettings(blockedSites: (0..<GestoSettings.maximumBlockedSites).map {
            BlockedSiteEntry(site: site("h\($0).com"), isPaused: $0 == 0)
        })
        #expect(settings.blockedSites.count == GestoSettings.maximumBlockedSites)
        #expect(settings.addSite(site("new.com")) == .limitReached(site("new.com")))
        #expect(settings.addSite(site("h1.com")) == .alreadyCovered(site("h1.com")))
        #expect(settings.addSite(site("h0.com")) == .resumed(site("h0.com")))
        #expect(settings.blockedSites.count == GestoSettings.maximumBlockedSites)
        #expect(settings.disableCurrentSite(host: "new.com") == .limitReached)
    }

    @Test("a link on a subdomain of an active domain is covered, a link on a subdomain of a link is not")
    func parentCoverage() {
        var settings = make([("a.com", nil, false), ("b.com", "/x", false)])
        #expect(settings.addSite(site("sub.a.com", "/x")) == .alreadyCovered(site("sub.a.com", "/x")))
        #expect(settings.addSite(site("sub.b.com", "/x/y")) == .added(site("sub.b.com", "/x/y")))
        #expect(settings.addSite(site("b.com", "/x/y")) == .alreadyCovered(site("b.com", "/x/y")))
        #expect(settings.addSite(site("b.com", "/xy")) == .added(site("b.com", "/xy")))
    }

    @Test("a new site is added at its sorted position")
    func addsNewSite() {
        var settings = make([("a.com", nil, false), ("c.com", nil, false)])
        #expect(settings.addSite(site("b.com")) == .added(site("b.com")))
        #expect(settings.blockedSites.map(\.site.displayName) == ["a.com", "b.com", "c.com"])
    }

    @Test("an identical active entry is already covered")
    func identicalActive() {
        var settings = make([("a.com", "/x", false)])
        #expect(settings.addSite(site("a.com", "/x")) == .alreadyCovered(site("a.com", "/x")))
        #expect(settings.blockedSites.count == 1)
    }

    @Test("an identical paused entry is resumed")
    func identicalPaused() {
        var settings = make([("a.com", nil, true)])
        #expect(settings.addSite(site("www.a.com")) == .resumed(site("a.com")))
        #expect(settings.blockedSites.map(\.isPaused) == [false])
    }

    @Test("a site below an active domain is already covered")
    func coveredByActiveDomain() {
        var settings = make([("a.com", nil, false)])
        #expect(settings.addSite(site("a.com", "/docs")) == .alreadyCovered(site("a.com", "/docs")))
        #expect(settings.addSite(site("docs.a.com")) == .alreadyCovered(site("docs.a.com")))
        #expect(settings.addSite(site("docs.a.com", "/x")) == .alreadyCovered(site("docs.a.com", "/x")))
        #expect(settings.blockedSites.count == 1)
    }

    @Test("a paused domain covers nothing")
    func pausedDomainDoesNotCover() {
        var settings = make([("a.com", nil, true)])
        #expect(settings.addSite(site("a.com", "/docs")) == .added(site("a.com", "/docs")))
        #expect(settings.addSite(site("docs.a.com")) == .added(site("docs.a.com")))
    }

    @Test("a link is covered by an active link on the same host with a shorter or equal path")
    func coveredByActiveLink() {
        var settings = make([("a.com", "/docs", false)])
        #expect(settings.addSite(site("a.com", "/docs/a")) == .alreadyCovered(site("a.com", "/docs/a")))
        #expect(settings.addSite(site("www.a.com", "/docs/a/b")) == .alreadyCovered(site("a.com", "/docs/a/b")))
        #expect(settings.blockedSites.count == 1)
    }

    @Test("a link that is not covered is added")
    func notCoveredByLink() {
        var settings = make([("a.com", "/docs/a", false), ("a.com", "/paused", true)])
        #expect(settings.addSite(site("a.com", "/docsx")) == .added(site("a.com", "/docsx")))
        #expect(settings.addSite(site("a.com", "/docs")) == .added(site("a.com", "/docs")))
        #expect(settings.addSite(site("a.com", "/paused/x")) == .added(site("a.com", "/paused/x")))
        #expect(settings.addSite(site("b.com", "/docs")) == .added(site("b.com", "/docs")))
    }

    @Test("adding a domain keeps the links below it")
    func domainKeepsLinks() {
        var settings = make([("a.com", "/x", false)])
        #expect(settings.addSite(site("a.com")) == .added(site("a.com")))
        #expect(settings.blockedSites.map(\.site.displayName) == ["a.com", "a.com/x"])
    }

    @Test("setSitePaused pauses, resumes and reports unknown sites")
    func setSitePaused() {
        var settings = make([("a.com", nil, false), ("a.com", "/x", false)])
        #expect(settings.setSitePaused(site("a.com", "/x"), true) == true)
        #expect(settings.blockedSites.map(\.isPaused) == [false, true])
        #expect(settings.setSitePaused(site("a.com", "/x"), true) == true)
        #expect(settings.blockedSites.map(\.isPaused) == [false, true])
        #expect(settings.setSitePaused(site("a.com", "/x"), false) == true)
        #expect(settings.blockedSites.map(\.isPaused) == [false, false])
        #expect(settings.setSitePaused(site("b.com"), true) == false)
    }

    @Test("removeSite removes an entry and reports unknown sites")
    func removeSite() {
        var settings = make([("a.com", nil, true), ("a.com", "/x", false)])
        #expect(settings.removeSite(site("a.com")) == true)
        #expect(settings.blockedSites.map(\.site.displayName) == ["a.com/x"])
        #expect(settings.removeSite(site("a.com")) == false)
        #expect(settings.removeSite(site("a.com", "/x")) == true)
        #expect(settings.blockedSites.isEmpty)
    }

    @Test("disableCurrentSite resumes a paused domain")
    func disableCurrentSiteResumes() {
        var settings = make([("example.com", nil, true)])
        #expect(settings.disableCurrentSite(host: "www.example.com") == .resumed(host: "example.com"))
        #expect(settings.disabledSites == ["example.com"])
    }

    @Test("disableCurrentSite reports a subdomain of an active domain as covered")
    func disableCurrentSiteCovered() {
        var settings = make([("example.com", nil, false)])
        #expect(settings.disableCurrentSite(host: "docs.example.com") == .alreadyCovered(host: "docs.example.com"))
    }

    @Test("activeBlockedLinks holds only active links")
    func activeLinks() {
        let settings = make([("a.com", nil, false), ("b.com", "/x", false), ("c.com", "/y", true)])
        #expect(settings.activeBlockedLinks == BlockedLinks([site("b.com", "/x")]))
        #expect(GestoSettings().activeBlockedLinks.isEmpty)
    }
}

/// Counts host and page reads separately.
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
@Suite("Gesture block state with links")
struct GestureBlockStateLinkTests {
    private func settings(_ entries: [(String, String?, Bool)]) -> GestoSettings {
        GestoSettings(blockedSites: entries.map { BlockedSiteEntry(site: BlockedSite(host: $0.0, path: $0.1)!, isPaused: $0.2) })
    }

    @Test("nothing is blocked by default")
    func unblockedHasNoLinks() {
        #expect(GestureBlockState.unblocked.linksToCheck.isEmpty)
        #expect(GestureBlockState().linksToCheck == .none)
    }

    @Test("only paused entries leave both sets empty and nothing is read")
    func pausedOnly() {
        let state = settings([("a.com", nil, true), ("b.com", "/x", true)])
            .gestureBlockState(frontmostBundleIdentifier: "com.apple.Safari", frontmostShowsWebsites: true)
        #expect(state.sitesToCheck.isEmpty)
        #expect(state.linksToCheck.isEmpty)
        let source = FakePageSource(host: "a.com", path: "/x")
        #expect(state.allowsGesture(siteSource: source))
        #expect(source.hostReadCount == 0)
        #expect(source.pageReadCount == 0)
    }

    @Test("links are checked with one page read and no host read")
    func linksOnly() {
        let state = settings([("youtube.com", "/watch", false)])
            .gestureBlockState(frontmostBundleIdentifier: "com.apple.Safari", frontmostShowsWebsites: true)
        #expect(state.sitesToCheck.isEmpty)
        #expect(!state.linksToCheck.isEmpty)

        let blocked = FakePageSource(host: "youtube.com", path: "/watch/abc")
        #expect(!state.allowsGesture(siteSource: blocked))
        #expect(blocked.pageReadCount == 1)
        #expect(blocked.hostReadCount == 0)

        let allowed = FakePageSource(host: "youtube.com", path: "/feed")
        #expect(state.allowsGesture(siteSource: allowed))
    }

    @Test("domains only still take the host-only read")
    func domainsOnly() {
        let state = settings([("example.com", nil, false)])
            .gestureBlockState(frontmostBundleIdentifier: "com.apple.Safari", frontmostShowsWebsites: true)
        #expect(state.sitesToCheck == ["example.com"])
        #expect(state.linksToCheck.isEmpty)
        let source = FakePageSource(host: "example.com", path: "/a")
        #expect(!state.allowsGesture(siteSource: source))
        #expect(source.hostReadCount == 1)
        #expect(source.pageReadCount == 0)
    }

    @Test("an app that shows no websites checks neither sites nor links")
    func nonBrowser() {
        let state = settings([("a.com", nil, false), ("b.com", "/x", false)])
            .gestureBlockState(frontmostBundleIdentifier: "com.apple.finder", frontmostShowsWebsites: false)
        #expect(state.sitesToCheck.isEmpty)
        #expect(state.linksToCheck.isEmpty)
    }

    @Test("a disabled app blocks before any read")
    func appFirst() {
        let state = GestureBlockState(isFrontmostAppDisabled: true, sitesToCheck: [], linksToCheck: BlockedLinks([BlockedSite(host: "a.com", path: "/x")!]))
        let source = FakePageSource(host: "a.com", path: "/x")
        #expect(!state.allowsGesture(siteSource: source))
        #expect(source.pageReadCount == 0)
    }

    @Test("a nil source turns the link rule off")
    func nilSource() {
        let state = GestureBlockState(linksToCheck: BlockedLinks([BlockedSite(host: "a.com", path: "/x")!]))
        #expect(state.allowsGesture(siteSource: nil))
    }

    @Test("active domains with only paused links read the host, never the path")
    func activeDomainsPausedLinks() {
        let state = settings([("a.com", nil, false), ("b.com", "/x", true)])
            .gestureBlockState(frontmostBundleIdentifier: "com.apple.Safari", frontmostShowsWebsites: true)
        #expect(state.linksToCheck.isEmpty)
        let source = FakePageSource(host: "b.com", path: "/x")
        #expect(state.allowsGesture(siteSource: source))
        #expect(source.hostReadCount == 1)
        #expect(source.pageReadCount == 0)
    }

    @Test("an IPv6 link blocks from the browser's bracketed host to the hit")
    func ipv6EndToEnd() throws {
        let site = try BlockedSiteInput.parse("[fe80::1]:8080/admin").get()
        let state = GestoSettings(blockedSites: [BlockedSiteEntry(site: site)])
            .gestureBlockState(frontmostBundleIdentifier: "com.apple.Safari", frontmostShowsWebsites: true)
        #expect(!state.allowsGesture(siteSource: FakePageSource(host: "[fe80::1]", path: "/admin/x")))
        #expect(!state.allowsGesture(siteSource: FakePageSource(host: "fe80::1", path: "/admin")))
        #expect(state.allowsGesture(siteSource: FakePageSource(host: "[fe80::1]", path: "/other")))
    }
}
