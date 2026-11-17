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
