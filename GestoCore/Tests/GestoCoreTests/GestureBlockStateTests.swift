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
