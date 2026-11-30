import Testing
@testable import GestoCore

@Suite("Link paths")
struct LinkPathTests {
    private static let normalizationCases: [(input: String, expected: String)] = [
        ("", ""),
        ("/", ""),
        ("/docs/", "/docs"),
        ("/docs//", "/docs"),
        ("docs", "/docs"),
        ("/a?b#c", "/a"),
        ("?x", ""),
        ("#frag", ""),
        ("/M%c3%bcller", "/M%C3%BCller"),
        ("/Müller", "/M%C3%BCller"),
        ("/a b", "/a%20b"),
        ("/100%", "/100%25"),
        ("/%zz", "/%25zz"),
        ("/%2", "/%252"),
        ("/a/b/c", "/a/b/c"),
        ("/Docs", "/Docs"),
        // Characters browsers may report raw or encoded converge on the encoded form.
        ("/a|b", "/a%7Cb"),
        ("/a%7cb", "/a%7Cb"),
        ("/{x}", "/%7Bx%7D"),
        ("/a^b\\c", "/a%5Eb%5Cc"),
        ("/\"q\"<>`", "/%22q%22%3C%3E%60"),
        ("/a[1]", "/a%5B1%5D"),
        // Dot segments are resolved like a browser does.
        ("/a/../b", "/b"),
        ("/a/./b", "/a/b"),
        ("/a/b/..", "/a"),
        ("/a/..", ""),
        ("/../a", "/a"),
        ("/a/%2e%2E/b", "/b"),
        ("/a/.%2e/b", "/b"),
        ("/a/%2e/b", "/a/b"),
        ("/a//../b", "/a/b"),
        ("/.hidden", "/.hidden"),
        ("/a...", "/a..."),
        ("/a/../..", ""),
        ("/%2e%2E", ""),
        ("/a/%2E%2e", ""),
        ("//a", "//a"),
        ("/a\u{0}b", "/a%00b"),
        ("/%41%", "/%41%25"),
        ("/%", "/%25"),
        // "%2F" is not a slash, so it is kept and differs from "/".
        ("/a%2fb", "/a%2Fb"),
    ]

    @Test("paths are canonicalized", arguments: normalizationCases)
    func normalizesPath(_ testCase: (input: String, expected: String)) {
        #expect(DisabledSites.normalize(path: testCase.input) == testCase.expected)
    }

    @Test("%2F stays different from a slash")
    func encodedSlashDiffersFromSlash() {
        #expect(DisabledSites.normalize(path: "/a%2Fb") != DisabledSites.normalize(path: "/a/b"))
        #expect(!DisabledSites.path("/a%2Fb", isWithin: "/a"))
    }

    @Test("paths are case-sensitive")
    func keepsCase() {
        #expect(DisabledSites.normalize(path: "/Docs") != DisabledSites.normalize(path: "/docs"))
    }

    @Test("path normalization is idempotent", arguments: normalizationCases.map(\.input))
    func normalizeIsIdempotent(_ input: String) {
        let once = DisabledSites.normalize(path: input)
        #expect(DisabledSites.normalize(path: once) == once)
    }

    @Test("a path is within itself and below it on segment boundaries")
    func pathWithin() {
        #expect(DisabledSites.path("/docs", isWithin: "/docs"))
        #expect(DisabledSites.path("/docs/a", isWithin: "/docs"))
        #expect(DisabledSites.path("/docs/a/b", isWithin: "/docs"))
    }

    @Test("a path is not within a sibling that merely shares a prefix")
    func pathNotWithin() {
        #expect(!DisabledSites.path("/docsx", isWithin: "/docs"))
        #expect(!DisabledSites.path("/doc", isWithin: "/docs"))
        #expect(!DisabledSites.path("", isWithin: "/docs"))
    }

    @Test("an empty entry path covers nothing")
    func emptyEntryPath() {
        #expect(!DisabledSites.path("/docs", isWithin: ""))
        #expect(!DisabledSites.path("", isWithin: ""))
    }
}

@Suite("BlockedSite")
struct BlockedSiteTests {
    @Test("host and path are normalized")
    func normalizesParts() throws {
        let site = try #require(BlockedSite(host: "WWW.Example.com", path: "/docs/?x=1"))
        #expect(site.host == "example.com")
        #expect(site.path == "/docs")
        #expect(site.isLink)
    }

    @Test("a missing path gives a domain")
    func domain() throws {
        let site = try #require(BlockedSite(host: "example.com"))
        #expect(site.path == nil)
        #expect(!site.isLink)
    }

    @Test("a root path gives a domain", arguments: ["/", "", "//", "/?q=1", "#top"])
    func rootPathIsDomain(_ path: String) throws {
        let site = try #require(BlockedSite(host: "example.com", path: path))
        #expect(site.path == nil)
    }

    @Test("an invalid host gives nil", arguments: ["", "exa mple.com", "https://example.com", "a..b"])
    func invalidHost(_ host: String) {
        #expect(BlockedSite(host: host) == nil)
        #expect(BlockedSite(host: host, path: "/a") == nil)
    }

    @Test("the path length is capped after normalization")
    func pathLengthLimit() {
        let atLimit = "/" + String(repeating: "a", count: BlockedSite.maximumPathLength - 1)
        #expect(BlockedSite(host: "example.com", path: atLimit) != nil)
        #expect(BlockedSite(host: "example.com", path: atLimit + "a") == nil)
    }

    @Test("displayName joins host and path")
    func displayName() throws {
        #expect(try #require(BlockedSite(host: "example.com")).displayName == "example.com")
        #expect(try #require(BlockedSite(host: "youtube.com", path: "/watch")).displayName == "youtube.com/watch")
    }

    @Test("domains sort exactly like the old string sort")
    func domainsSortLikeStrings() throws {
        let hosts = ["b.com", "a.com", "a.co", "a-b.com", "z.org", "a.com.au"]
        let sites = try hosts.map { try #require(BlockedSite(host: $0)) }
        #expect(sites.sorted().map(\.host) == hosts.sorted())
    }

    @Test("a domain sorts before its links")
    func domainBeforeLinks() throws {
        let domain = try #require(BlockedSite(host: "example.com"))
        let link = try #require(BlockedSite(host: "example.com", path: "/a"))
        #expect(domain < link)
        #expect(!(link < domain))
    }

    @Test("sites are equal when host and path are equal")
    func equality() throws {
        let one = try #require(BlockedSite(host: "www.example.com", path: "/a/"))
        let two = try #require(BlockedSite(host: "example.com", path: "/a"))
        #expect(one == two)
        #expect(one.hashValue == two.hashValue)
    }
}

@Suite("BlockedLinks")
struct BlockedLinksTests {
    private static func links(_ entries: [(String, String?)]) throws -> BlockedLinks {
        BlockedLinks(try entries.map { try #require(BlockedSite(host: $0.0, path: $0.1)) })
    }

    @Test("no links is empty and matches nothing")
    func empty() {
        #expect(BlockedLinks.none.isEmpty)
        #expect(BlockedLinks().isEmpty)
        #expect(!BlockedLinks.none.contains(host: "example.com", path: "/a"))
    }

    @Test("domains passed to init are ignored")
    func ignoresDomains() throws {
        let links = try Self.links([("example.com", nil)])
        #expect(links.isEmpty)
        #expect(!links.contains(host: "example.com", path: "/a"))
    }

    @Test("the host matches exactly after normalization, subdomains do not match")
    func exactHost() throws {
        let links = try Self.links([("youtube.com", "/watch")])
        #expect(links.contains(host: "youtube.com", path: "/watch"))
        #expect(links.contains(host: "www.youtube.com", path: "/watch/x"))
        #expect(!links.contains(host: "music.youtube.com", path: "/watch"))
        #expect(!links.contains(host: "notyoutube.com", path: "/watch"))
    }

    @Test("paths match on segment boundaries")
    func segmentBoundaries() throws {
        let links = try Self.links([("example.com", "/docs")])
        #expect(links.contains(host: "example.com", path: "/docs"))
        #expect(links.contains(host: "example.com", path: "/docs/"))
        #expect(links.contains(host: "example.com", path: "/docs/a/b"))
        #expect(!links.contains(host: "example.com", path: "/docsx"))
        #expect(!links.contains(host: "example.com", path: "/other"))
    }

    @Test("the page path is normalized before matching")
    func normalizesPagePath() throws {
        let links = try Self.links([("example.com", "/M%C3%BCller")])
        #expect(links.contains(host: "example.com", path: "/M%c3%bcller/x"))
        #expect(links.contains(host: "example.com", path: "/Müller"))
        #expect(!links.contains(host: "example.com", path: "/müller"))
    }

    @Test("the root page never matches")
    func rootNeverMatches() throws {
        let links = try Self.links([("example.com", "/a")])
        #expect(!links.contains(host: "example.com", path: ""))
        #expect(!links.contains(host: "example.com", path: "/"))
    }

    @Test("several links on one host and on several hosts")
    func several() throws {
        let links = try Self.links([("a.com", "/x"), ("a.com", "/y"), ("b.com", "/z")])
        #expect(links.contains(host: "a.com", path: "/y/1"))
        #expect(links.contains(host: "b.com", path: "/z"))
        #expect(!links.contains(host: "b.com", path: "/x"))
    }

    @Test("an IP address host works and a bad host does not match")
    func ipHost() throws {
        let links = try Self.links([("192.168.0.1", "/admin")])
        #expect(links.contains(host: "192.168.0.1", path: "/admin/users"))
        #expect(!links.contains(host: "exa mple.com", path: "/admin"))
        #expect(!links.contains(host: "", path: "/admin"))
    }

    @Test("equal contents are equal")
    func equatable() throws {
        #expect(try Self.links([("a.com", "/x")]) == Self.links([("www.a.com", "/x/")]))
        #expect(try Self.links([("a.com", "/x")]) != Self.links([("a.com", "/y")]))
    }
}

@Suite("Blocked entries")
struct BlockedEntryTests {
    @Test("entries are active by default and pausing is a value change")
    func pausing() throws {
        let site = try #require(BlockedSite(host: "example.com"))
        var entry = BlockedSiteEntry(site: site)
        #expect(!entry.isPaused)
        entry.isPaused = true
        #expect(entry == BlockedSiteEntry(site: site, isPaused: true))

        var appEntry = BlockedAppEntry(app: .finder)
        #expect(!appEntry.isPaused)
        appEntry.isPaused = true
        #expect(appEntry == BlockedAppEntry(app: .finder, isPaused: true))
    }
}

@Suite("Blocked links hardening")
struct BlockedLinksHardeningTests {
    @Test("IPv6 display names keep their brackets and parse back")
    func ipv6DisplayName() throws {
        let site = try #require(BlockedSite(host: "fe80::1", path: "/a"))
        #expect(site.displayName == "[fe80::1]/a")
        #expect(BlockedSiteInput.parse(site.displayName) == .success(site))
        let domain = try #require(BlockedSite(host: "::1"))
        #expect(domain.displayName == "[::1]")
        #expect(BlockedSiteInput.parse(domain.displayName) == .success(domain))
    }

    @Test("a link with characters browsers encode matches the encoded page")
    func encodedCharacters() throws {
        let links = BlockedLinks([try #require(BlockedSite(host: "a.com", path: "/x|y/{z}"))])
        #expect(links.contains(host: "a.com", path: "/x%7Cy/%7Bz%7D/deeper"))
        #expect(links.contains(host: "a.com", path: "/x|y/{z}"))
    }

    @Test("a page below a dot segment is compared after resolving it")
    func dotSegmentsInPage() throws {
        let links = BlockedLinks([try #require(BlockedSite(host: "a.com", path: "/docs"))])
        #expect(links.contains(host: "a.com", path: "/x/../docs/a"))
        #expect(!links.contains(host: "a.com", path: "/docs/../x"))
    }

    @Test("a page path over the limit is never blocked as a link, one at the limit is")
    func pagePathLimit() throws {
        let links = BlockedLinks([try #require(BlockedSite(host: "a.com", path: "/docs"))])
        let prefix = "/docs/"
        let atLimit = prefix + String(repeating: "a", count: BlockedLinks.maximumPagePathLength - prefix.utf8.count)
        #expect(links.contains(host: "a.com", path: atLimit))
        #expect(!links.contains(host: "a.com", path: atLimit + "a"))
    }

@Suite("Blocked links matching")
struct BlockedLinksMatchingTests {
    private func links(_ paths: [String], host: String = "a.com") throws -> BlockedLinks {
        BlockedLinks(try paths.map { try #require(BlockedSite(host: host, path: $0)) })
    }

    @Test("a link covers its path and the paths below, never a parent or a sibling prefix")
    func prefixes() throws {
        let links = try links(["/a/b"])
        #expect(links.contains(host: "a.com", path: "/a/b"))
        #expect(links.contains(host: "a.com", path: "/a/b/c/d"))
        #expect(!links.contains(host: "a.com", path: "/a"))
        #expect(!links.contains(host: "a.com", path: "/a/bc"))
        #expect(!links.contains(host: "a.com", path: "/x/a/b"))
    }

    @Test("the entry of a parent path is found among many")
    func manyEntries() throws {
        let links = try links((0..<500).map { "/p\($0)" } + ["/deep/x"])
        #expect(links.contains(host: "a.com", path: "/deep/x/y/z"))
        #expect(links.contains(host: "a.com", path: "/p499/q"))
        #expect(!links.contains(host: "a.com", path: "/p500"))
    }

    @Test("a worst-case page path against many links stays fast")
    func worstCaseIsBounded() throws {
        let links = try links((0..<1000).map { "/p\($0)" })
        let path = "/p1/" + String(repeating: "a/", count: (BlockedLinks.maximumPagePathLength - 4) / 2)
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for _ in 0..<100 { _ = links.contains(host: "a.com", path: path) }
        }
        // 100 presses; the bound is what a press may take before it feels slow (100 ms), not a benchmark.
        // Debug builds on a shared Linux runner need about 20 ms per press here, so a tighter bound
        // (2 s for all 100 was tried) fails on noise alone.
        #expect(elapsed < .seconds(10))
    }

    @Test("a stored path with the length of a page prefix but other characters does not match")
    func sameLengthOtherPath() throws {
        let links = try links(["/a/c", "/x"])
        #expect(!links.contains(host: "a.com", path: "/a/b"))
        #expect(!links.contains(host: "a.com", path: "/a/b/d"))
        #expect(!links.contains(host: "a.com", path: "/y/b"))
        #expect(links.contains(host: "a.com", path: "/a/c/d"))
        #expect(links.contains(host: "a.com", path: "/x/b"))
    }

    @Test("a worst-case page path stays fast when stored paths have the length of every prefix")
    func worstCaseEveryLengthIsBounded() throws {
        // Stored paths of length 3, 5, 7, ... ("/qa", "/qaa", ...) never match the page path, but each
        // has the length of one of its prefixes, so each press compares up to 1000 prefixes.
        let links = try links((0..<1000).map { "/q" + String(repeating: "a", count: 1 + 2 * $0) })
        let path = "/p1/" + String(repeating: "a/", count: (BlockedLinks.maximumPagePathLength - 4) / 2)
        let clock = ContinuousClock()
        var matched = false
        let elapsed = clock.measure {
            for _ in 0..<100 { matched = matched || links.contains(host: "a.com", path: path) }
        }
        #expect(!matched)
        // 100 presses; the bound is what a press may take before it feels slow (100 ms), not a benchmark.
        // Debug builds on a shared Linux runner need about 20 ms per press here, so a tighter bound
        // (2 s for all 100 was tried) fails on noise alone.
        #expect(elapsed < .seconds(10))
    }

    @Test("a link on a subdomain is not matched from the parent host and the reverse")
    func exactHost() throws {
        let links = try links(["/x"], host: "sub.a.com")
        #expect(!links.contains(host: "a.com", path: "/x"))
        #expect(!links.contains(host: "other.sub.a.com", path: "/x"))
        #expect(links.contains(host: "SUB.a.com.", path: "/x/y"))
    }
}
}
