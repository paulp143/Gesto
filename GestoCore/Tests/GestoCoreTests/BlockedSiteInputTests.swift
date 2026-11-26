import Testing
@testable import GestoCore

@Suite("BlockedSiteInput")
struct BlockedSiteInputTests {
    private static let domainCases: [(input: String, host: String)] = [
        ("example.com", "example.com"),
        ("www.example.com", "example.com"),
        (" Example.COM ", "example.com"),
        ("\texample.com\n", "example.com"),
        ("https://example.com", "example.com"),
        ("https://example.com/", "example.com"),
        ("http://user:pw@www.example.com:8080/?q#f", "example.com"),
        ("//example.com", "example.com"),
        ("localhost:3000", "localhost"),
        ("[::1]:8080", "::1"),
        ("1.2.3.4", "1.2.3.4"),
        ("example.com?x=1", "example.com"),
        ("example.com#top", "example.com"),
        ("https://sub.example.com", "sub.example.com"),
    ]

    private static let linkCases: [(input: String, host: String, path: String)] = [
        ("https://www.youtube.com/watch?v=abc", "youtube.com", "/watch"),
        ("example.com/docs/", "example.com", "/docs"),
        ("HTTPS://Example.com/A/B", "example.com", "/A/B"),
        ("http://example.com:8080/a/b#c", "example.com", "/a/b"),
        ("//example.com/a", "example.com", "/a"),
        ("localhost:3000/app", "localhost", "/app"),
        ("example.com/Müller", "example.com", "/M%C3%BCller"),
    ]

    @Test("a domain or a URL without path gives a domain entry", arguments: domainCases)
    func parsesDomain(_ testCase: (input: String, host: String)) throws {
        let site = try BlockedSiteInput.parse(testCase.input).get()
        #expect(site.host == testCase.host)
        #expect(site.path == nil)
    }

    @Test("an input with a path gives a link entry", arguments: linkCases)
    func parsesLink(_ testCase: (input: String, host: String, path: String)) throws {
        let site = try BlockedSiteInput.parse(testCase.input).get()
        #expect(site.host == testCase.host)
        #expect(site.path == testCase.path)
    }

    @Test("empty or whitespace-only input is .empty", arguments: ["", " ", "   ", "\n\t "])
    func empty(_ input: String) {
        #expect(BlockedSiteInput.parse(input) == .failure(.empty))
    }

    @Test(
        "a scheme other than http and https is .unsupportedScheme",
        arguments: [
            "ftp://x.com", "file:///tmp", "mailto:a@b.com", "javascript:alert(1)", "about:blank",
            "chrome://newtab", "FTP://x.com", "data:text/plain,hi",
        ]
    )
    func unsupportedScheme(_ input: String) {
        #expect(BlockedSiteInput.parse(input) == .failure(.unsupportedScheme))
    }

    @Test(
        "malformed addresses are .invalidAddress",
        arguments: [
            "https:example.com", "exa mple.com", "http://", "https://a..b/", "example.com:80x",
            "example.com:123456", "[::1", "https:///a", "http://:80", "a\u{0}b.com",
        ]
    )
    func invalidAddress(_ input: String) {
        #expect(BlockedSiteInput.parse(input) == .failure(.invalidAddress))
    }

    @Test("input over the limit is .tooLong")
    func tooLongInput() {
        let input = "example.com/" + String(repeating: "a", count: BlockedSiteInput.maximumInputLength)
        #expect(BlockedSiteInput.parse(input) == .failure(.tooLong))
    }

    @Test("a path over the limit is .tooLong, at the limit it is accepted")
    func tooLongPath() throws {
        let atLimit = "/" + String(repeating: "a", count: BlockedSite.maximumPathLength - 1)
        let accepted = try BlockedSiteInput.parse("example.com" + atLimit).get()
        #expect(accepted.path == atLimit)
        #expect(BlockedSiteInput.parse("example.com" + atLimit + "a") == .failure(.tooLong))
    }

    @Test("the host is validated before the path length")
    func invalidHostBeatsLongPath() {
        let input = "exa mple.com/" + String(repeating: "a", count: 3000)
        #expect(BlockedSiteInput.parse(input) == .failure(.invalidAddress))
    }

    @Test("parsing the display name of a parsed site gives the same site")
    func roundTrip() throws {
        let inputs = Self.domainCases.map(\.input) + Self.linkCases.map(\.input)
        for input in inputs {
            let site = try BlockedSiteInput.parse(input).get()
            #expect(BlockedSiteInput.parse(site.displayName) == .success(site), "input: \(input)")
        }
    }

    @Test("scheme typos are invalid addresses, not hosts called http or https",
          arguments: ["https:/example.com/docs", "http:/", "https:", "http:", "https//example.com", "http//example.com/a", "https:example.com", "HTTPS:/x.com"])
    func schemeTypos(_ input: String) {
        #expect(BlockedSiteInput.parse(input) == .failure(.invalidAddress), "input: \(input)")
    }

    @Test("other schemes without // stay unsupported", arguments: ["mailto:a@b.com", "javascript:alert(1)", "about:blank", "data:text/html,x"])
    func otherSchemes(_ input: String) {
        #expect(BlockedSiteInput.parse(input) == .failure(.unsupportedScheme), "input: \(input)")
    }

    @Test("a host with an empty port still works")
    func emptyPort() throws {
        #expect(try BlockedSiteInput.parse("localhost:").get().host == "localhost")
    }

    @Test("invisible characters inside the text are rejected",
          arguments: ["example.com/a\u{00A0}b", "example.com/a\u{200B}b", "exa\u{FEFF}mple.com", "example.com/\u{2028}x", "example.com/\u{00AD}x", "example.com/a\u{3000}b"])
    func invisibleInside(_ input: String) {
        #expect(BlockedSiteInput.parse(input) == .failure(.invalidAddress), "input: \(input.unicodeScalars.map(\.value))")
    }

    @Test("invisible characters around the text are trimmed")
    func invisibleAround() throws {
        let site = try BlockedSiteInput.parse("\u{00A0}\u{200B}example.com/docs\u{FEFF}\u{00A0}").get()
        #expect(site.host == "example.com")
        #expect(site.path == "/docs")
        #expect(BlockedSiteInput.parse("\u{00A0}\u{200B}") == .failure(.empty))
    }

    @Test("a bare IPv6 literal with letters is a host, not a scheme", arguments: ["fe80::1", "FE80::1/a", "abcd::", "dead:beef::1"])
    func bareIPv6(_ input: String) throws {
        let site = try BlockedSiteInput.parse(input).get()
        #expect(site.host.contains(":"))
    }

    @Test("an IPv6 literal that is invalid is an invalid address", arguments: ["fe80:::1", "fe80::g1"])
    func badIPv6(_ input: String) {
        #expect(BlockedSiteInput.parse(input) != .success(try! BlockedSiteInput.parse("::1").get()))
        if case .success = BlockedSiteInput.parse(input) { Issue.record("accepted \(input)") }
    }

    @Test("dot segments in the input are resolved")
    func dotSegments() throws {
        let site = try BlockedSiteInput.parse("example.com/a/../b").get()
        #expect(site.path == "/b")
        #expect(try BlockedSiteInput.parse("example.com/a/..").get().path == nil)
    }

    @Test("characters browsers encode give the encoded path", arguments: ["example.com/a|b", "example.com/a%7Cb"])
    func encodedPathCharacters(_ input: String) throws {
        #expect(try BlockedSiteInput.parse(input).get().path == "/a%7Cb")
    }

    @Test("userinfo with a colon does not leak into the host")
    func userinfo() throws {
        #expect(try BlockedSiteInput.parse("https://user:pass@example.com/a").get().host == "example.com")
        // Without a scheme "user:pass@…" cannot be told from "mailto:a@b.com", which must stay rejected.
        #expect(BlockedSiteInput.parse("mailto:a@b.com") == .failure(.unsupportedScheme))
    }

    @Test("a semicolon parameter stays in the path")
    func semicolon() throws {
        #expect(try BlockedSiteInput.parse("example.com/a;b=1").get().path == "/a;b=1")
    }

    @Test("a backslash is rejected, because browsers read it as a slash",
          arguments: ["https://example.com\\@evil.com/", "https://evil.com\\@example.com", "http://example.com\\.evil.com", "example.com\\docs"])
    func backslash(_ input: String) {
        #expect(BlockedSiteInput.parse(input) == .failure(.invalidAddress), "input: \(input)")
    }

    @Test("an email address is not a website, userinfo after a scheme still is stripped", arguments: ["me@example.com", "a@b.co/x"])
    func emailAddress(_ input: String) {
        #expect(BlockedSiteInput.parse(input) == .failure(.invalidAddress), "input: \(input)")
    }

    @Test("a huge input is rejected as too long, also made of multi-byte characters")
    func hugeInput() {
        #expect(BlockedSiteInput.parse(String(repeating: "a", count: 1_000_000)) == .failure(.tooLong))
        #expect(BlockedSiteInput.parse("example.com/" + String(repeating: "ü", count: 3000)) == .failure(.tooLong))
    }

    @Test("host case is lowercased and path case kept")
    func caseHandling() throws {
        let site = try BlockedSiteInput.parse("HTTP://Example.COM/Path").get()
        #expect(site.host == "example.com")
        #expect(site.path == "/Path")
    }

    @Test("ports and brackets", arguments: ["example.com:99999999", "http://[::1]:80x", "[::1", "//", "https://"])
    func badAuthorities(_ input: String) {
        #expect(BlockedSiteInput.parse(input) == .failure(.invalidAddress), "input: \(input)")
    }

    @Test("a lone slash and question mark path give a domain, a trailing dot is dropped")
    func domainForms() throws {
        #expect(try BlockedSiteInput.parse("example.com/?").get().path == nil)
        let site = try BlockedSiteInput.parse("example.com./a").get()
        #expect(site.host == "example.com")
        #expect(site.path == "/a")
    }
}
