import Testing
@testable import GestoCore

@Suite("DisabledSites")
struct DisabledSitesTests {
    private static let validInputs = [
        "example.com", "docs.example.com", "localhost", "my_host.example.com",
        "xn--mnchen-3ya.de", "123.example.com", "192.168.0.1", "::1",
        "2001:db8::1", "::ffff:1.2.3.4", "www.com",
        "WWW.Example.COM.", "[2001:DB8::1]", "www.www.com", "1.2.3.4.",
    ]

    @Test("host names are lowercased")
    func normalizesCase() {
        #expect(DisabledSites.normalize(host: "Example.COM") == "example.com")
    }

    @Test("a leading www. is removed", arguments: ["www.example.com", "WWW.Example.com.", "www.www.example.com"])
    func stripsLeadingWWW(_ host: String) {
        #expect(DisabledSites.normalize(host: host) == "example.com")
    }

    @Test("www. stays when only one label would remain")
    func keepsWWWWhenOnlyOneLabelWouldRemain() {
        #expect(DisabledSites.normalize(host: "www.com") == "www.com")
        #expect(DisabledSites.normalize(host: "www.") == "www")
    }

    @Test("one trailing dot is removed, a second one is invalid")
    func stripsOneTrailingDot() {
        #expect(DisabledSites.normalize(host: "example.com.") == "example.com")
        #expect(DisabledSites.normalize(host: "example.com..") == nil)
    }

    @Test("empty input and a lone dot are rejected", arguments: ["", "."])
    func rejectsEmptyAndDotOnly(_ host: String) {
        #expect(DisabledSites.normalize(host: host) == nil)
    }

    @Test(
        "non-host input is rejected",
        arguments: [
            " example.com", "example.com ", "exa mple.com", "example.com:8080",
            "https://example.com", "example.com/path", "user@example.com", "example..com",
            "münchen.de", "m%C3%BCnchen.de",
        ]
    )
    func rejectsNonHosts(_ host: String) {
        #expect(DisabledSites.normalize(host: host) == nil)
    }

    @Test(
        "punycode, underscores, localhost and numeric labels are kept",
        arguments: ["xn--mnchen-3ya.de", "my_host.example.com", "localhost", "123.example.com"]
    )
    func keepsValidNames(_ host: String) {
        #expect(DisabledSites.normalize(host: host) == host)
    }

    @Test("labels up to 63 bytes are accepted, 64 bytes are rejected")
    func enforcesLabelLength() {
        let label63 = String(repeating: "a", count: 63)
        let label64 = String(repeating: "a", count: 64)
        #expect(DisabledSites.normalize(host: "\(label63).com") == "\(label63).com")
        #expect(DisabledSites.normalize(host: "\(label64).com") == nil)
    }

    @Test("hosts up to 253 bytes are accepted, 254 bytes are rejected")
    func enforcesHostLength() {
        let host253 = [63, 63, 63, 61].map { String(repeating: "a", count: $0) }.joined(separator: ".")
        let host254 = [63, 63, 63, 62].map { String(repeating: "a", count: $0) }.joined(separator: ".")
        #expect(host253.utf8.count == 253)
        #expect(DisabledSites.normalize(host: host253) == host253)
        #expect(DisabledSites.normalize(host: host254) == nil)
    }

    @Test("dotted-decimal IPv4 is normalized")
    func normalizesIPv4() {
        #expect(DisabledSites.normalize(host: "192.168.0.1") == "192.168.0.1")
        #expect(DisabledSites.normalize(host: "192.168.0.1.") == "192.168.0.1")
    }

    @Test(
        "malformed IPv4 is rejected",
        arguments: ["256.1.1.1", "1.2.3", "01.2.3.4", "1.2.3.4.5", "example.123"]
    )
    func rejectsMalformedIPv4(_ host: String) {
        #expect(DisabledSites.normalize(host: host) == nil)
    }

    @Test("IPv6 is normalized with or without brackets, lowercased")
    func normalizesIPv6() {
        #expect(DisabledSites.normalize(host: "::1") == "::1")
        #expect(DisabledSites.normalize(host: "[::1]") == "::1")
        #expect(DisabledSites.normalize(host: "[2001:DB8::1]") == "2001:db8::1")
        #expect(DisabledSites.normalize(host: "::ffff:1.2.3.4") == "::ffff:1.2.3.4")
    }

    @Test(
        "malformed IPv6 is rejected",
        arguments: ["fe80::1%en0", "[::1]:8080", "1:2", ":::", "1::2::3", "[::1", "[]"]
    )
    func rejectsMalformedIPv6(_ host: String) {
        #expect(DisabledSites.normalize(host: host) == nil)
    }

    @Test("normalizing a normalized host changes nothing", arguments: validInputs)
    func normalizeIsIdempotent(_ input: String) throws {
        let once = try #require(DisabledSites.normalize(host: input))
        #expect(DisabledSites.normalize(host: once) == once)
    }

    @Test("an entry matches the host itself and its subdomains")
    func matchesExactAndSubdomains() {
        let sites: Set<String> = ["example.com"]
        for host in ["example.com", "www.example.com", "docs.example.com", "a.b.example.com", "EXAMPLE.com."] {
            #expect(DisabledSites.contains(host: host, in: sites), "\(host)")
        }
    }

    @Test("matching happens only on label boundaries")
    func matchesOnlyOnLabelBoundaries() {
        let sites: Set<String> = ["example.com"]
        for host in ["notexample.com", "example.com.evil.net", "example.co", "com"] {
            #expect(!DisabledSites.contains(host: host, in: sites), "\(host)")
        }
    }

    @Test("a subdomain entry does not cover its parent or siblings")
    func subdomainEntryDoesNotCoverParentOrSiblings() {
        let sites: Set<String> = ["docs.example.com"]
        #expect(DisabledSites.contains(host: "docs.example.com", in: sites))
        #expect(DisabledSites.contains(host: "x.docs.example.com", in: sites))
        #expect(!DisabledSites.contains(host: "example.com", in: sites))
        #expect(!DisabledSites.contains(host: "other.example.com", in: sites))
    }

    @Test("several entries can match the same host")
    func multipleMatchingEntries() {
        let sites: Set<String> = ["example.com", "docs.example.com"]
        #expect(DisabledSites.contains(host: "a.docs.example.com", in: sites))
    }

    @Test("IP addresses match exactly only")
    func ipAddressesMatchExactlyOnly() {
        #expect(DisabledSites.contains(host: "1.2.3.4", in: ["1.2.3.4"]))
        #expect(!DisabledSites.contains(host: "::ffff:1.2.3.4", in: ["1.2.3.4"]))
        // `2.3.4` is no entry `GestoSettings` could store. It only pins that an IP never suffix-matches.
        #expect(!DisabledSites.contains(host: "1.2.3.4", in: ["2.3.4"]))
        #expect(DisabledSites.contains(host: "[::1]", in: ["::1"]))
    }

    @Test("an empty set or an invalid host never matches")
    func emptySetOrInvalidHostNeverMatches() {
        #expect(!DisabledSites.contains(host: "example.com", in: []))
        let sites: Set<String> = ["example.com"]
        #expect(!DisabledSites.contains(host: "", in: sites))
        #expect(!DisabledSites.contains(host: "bad host", in: sites))
    }

    @Test("a trailing dot does not count against the length limit, but a 256-byte input is rejected")
    func trailingDotAndLengthLimit() {
        let host253 = [63, 63, 63, 61].map { String(repeating: "a", count: $0) }.joined(separator: ".")
        let host254 = [63, 63, 63, 62].map { String(repeating: "a", count: $0) }.joined(separator: ".")
        #expect(DisabledSites.normalize(host: host253 + ".") == host253)
        #expect(DisabledSites.normalize(host: host254 + ".") == nil)
        #expect(DisabledSites.normalize(host: String(repeating: "a", count: 256)) == nil)
    }

    @Test("IPv4 boundaries", arguments: [("0.0.0.0", "0.0.0.0"), ("255.255.255.255", "255.255.255.255"), ("1.2.3.4.", "1.2.3.4")])
    func acceptsIPv4Boundaries(_ input: String, _ expected: String) {
        #expect(DisabledSites.normalize(host: input) == expected)
    }

    @Test("more malformed IPv4 is rejected", arguments: ["1.2.3.256", "1000.1.1.1", "a.b.c.1", "123"])
    func rejectsMoreMalformedIPv4(_ host: String) {
        #expect(DisabledSites.normalize(host: host) == nil)
    }

    @Test("exactly the characters a-z, A-Z, 0-9, hyphen, underscore and dot are allowed in a label")
    func allowsOnlyHostCharacters() {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
        for value in UInt8(0)...UInt8(127) {
            let character = Character(UnicodeScalar(value))
            let result = DisabledSites.normalize(host: "a\(character)b.com")
            if allowed.contains(character) {
                #expect(result == "a\(character)b.com".lowercased(), "\(value)")
            } else if character != "." {
                #expect(result == nil, "\(value)")
            }
        }
        #expect(DisabledSites.normalize(host: ".example.com") == nil)
    }

    @Test("www. handling details")
    func wwwDetails() {
        #expect(DisabledSites.normalize(host: "www.www.com") == "www.com")
        #expect(DisabledSites.normalize(host: "wwwx.example.com") == "wwwx.example.com")
        #expect(DisabledSites.normalize(host: "www-a.example.com") == "www-a.example.com")
        #expect(DisabledSites.normalize(host: "www.1.2.3.4") == nil)
    }

    @Test("IPv6 boundaries")
    func ipv6Boundaries() {
        #expect(DisabledSites.normalize(host: "::") == "::")
        #expect(DisabledSites.normalize(host: "[::]") == "::")
        #expect(DisabledSites.normalize(host: "FE80::1") == "fe80::1")
        #expect(DisabledSites.normalize(host: "[:]") == nil)
        #expect(DisabledSites.normalize(host: "1:2:3:4:5:6:7:8") == "1:2:3:4:5:6:7:8")
        #expect(DisabledSites.normalize(host: "1:2:3:4:5:6:7:8:9") == nil)
    }

    @Test("a single-label entry covers every host below it, as documented")
    func singleLabelEntryCoversEverythingBelowIt() {
        #expect(DisabledSites.contains(host: "example.com", in: ["com"]))
        #expect(DisabledSites.contains(host: "localhost", in: ["localhost"]))
        #expect(!DisabledSites.contains(host: "example.org", in: ["com"]))
    }
}
