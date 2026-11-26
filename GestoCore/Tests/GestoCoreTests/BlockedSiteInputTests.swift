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
}
