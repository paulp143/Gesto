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
    ]

    @Test("paths are canonicalized", arguments: normalizationCases)
    func normalizesPath(_ testCase: (input: String, expected: String)) {
        #expect(DisabledSites.normalize(path: testCase.input) == testCase.expected)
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
