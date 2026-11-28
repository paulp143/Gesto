import Foundation
import Testing
@testable import GestoCore

@Suite("Blocked entries coding")
struct BlockedEntriesCodingTests {
    private func decode(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    /// The stored value of one top-level key as compact, key-sorted JSON without escaped slashes.
    private func fragment(_ settings: GestoSettings, _ key: String) throws -> String {
        let object = try JSONSerialization.jsonObject(with: settings.encodedData()) as? [String: Any]
        let value = try #require(object?[key])
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    private func site(_ host: String, _ path: String? = nil, paused: Bool = false) throws -> BlockedSiteEntry {
        BlockedSiteEntry(site: try #require(BlockedSite(host: host, path: path)), isPaused: paused)
    }

    private func app(_ identifier: String, paused: Bool = false) throws -> BlockedAppEntry {
        BlockedAppEntry(app: try #require(LauncherApp(bundleIdentifier: identifier, name: identifier.uppercased())), isPaused: paused)
    }

    // MARK: Decoding

    @Test("a legacy array of strings decodes to active domains")
    func legacySites() throws {
        let settings = decode(#"{"disabledSites":["b.com","www.a.com"]}"#)
        let expected = [try site("a.com"), try site("b.com")]
        #expect(settings.blockedSites == expected)
        #expect(settings.disabledSites == ["a.com", "b.com"])
    }

    @Test("legacy apps without a paused flag decode as active")
    func legacyApps() throws {
        let settings = decode(#"{"disabledApps":[{"bundleIdentifier":"com.x.a","name":"COM.X.A"}]}"#)
        let expected = [try app("com.x.a")]
        #expect(settings.blockedApps == expected)
    }

    @Test("strings, link objects and paused objects can be mixed")
    func mixedSites() throws {
        let settings = decode(#"{"disabledSites":["a.com",{"host":"n.org","paused":true},{"host":"y.com","path":"/w/"}]}"#)
        let expected = [
            try site("a.com"),
            try site("n.org", paused: true),
            try site("y.com", "/w"),
        ]
        #expect(settings.blockedSites == expected)
    }

    @Test("unusable elements are dropped one by one")
    func dropsInvalidSiteElements() throws {
        let longPath = "/" + String(repeating: "a", count: BlockedSite.maximumPathLength + 1)
        let json = """
        {"disabledSites":[
            {"path":"/x"},
            {"host":"y.com","path":5},
            {"host":"exa mple.com"},
            {"host":"long.com","path":"\(longPath)"},
            {"host":"p.com","paused":"yes"},
            42,
            null,
            "bad host"
        ]}
        """
        let settings = decode(json)
        let expected = [try site("p.com")]
        #expect(settings.blockedSites == expected)
    }

    @Test("a null path counts as a domain and a null paused flag as active")
    func nullFields() throws {
        let settings = decode(#"{"disabledSites":[{"host":"a.com","path":null,"paused":null}]}"#)
        let expected = [try site("a.com")]
        #expect(settings.blockedSites == expected)
    }

    @Test("objects that are really plain domains decode as domains and are written back as strings")
    func objectDomains() throws {
        let settings = decode(#"{"disabledSites":[{"host":"a.com","path":"/"},{"host":"b.com","path":""},{"host":"c.com","paused":false}]}"#)
        let expected = [try site("a.com"), try site("b.com"), try site("c.com")]
        #expect(settings.blockedSites == expected)
        #expect(try fragment(settings, "disabledSites") == #"["a.com","b.com","c.com"]"#)
    }

    @Test("a repeated site keeps the first entry")
    func duplicateSitesFirstWins() throws {
        let settings = decode(#"{"disabledSites":["a.com",{"host":"www.a.com","paused":true}]}"#)
        let expected = [try site("a.com")]
        #expect(settings.blockedSites == expected)
    }

    @Test("a non-array or null value takes the default", arguments: [#"{"disabledSites":"x"}"#, #"{"disabledSites":null}"#, #"{"disabledSites":{}}"#])
    func nonArraySites(_ json: String) {
        #expect(decode(json).blockedSites.isEmpty)
    }

    @Test("apps keep their order, read the paused flag and drop invalid elements")
    func apps() throws {
        let json = """
        {"disabledApps":[
            {"bundleIdentifier":"com.x.b","name":"B","paused":true},
            {"bundleIdentifier":"com.x.a","name":"A"},
            {"bundleIdentifier":"COM.X.B","name":"again"},
            {"bundleIdentifier":"has space"},
            {"name":"no id"},
            {"bundleIdentifier":"com.x.c","name":"C","paused":"yes"},
            7
        ]}
        """
        let settings = decode(json)
        #expect(settings.blockedApps.map(\.app.bundleIdentifier) == ["com.x.b", "com.x.a", "com.x.c"])
        #expect(settings.blockedApps.map(\.isPaused) == [true, false, false])
    }

    // MARK: Encoding

    @Test("active domains are written as plain strings, exactly as before")
    func encodesActiveDomainsAsStrings() throws {
        let settings = GestoSettings(blockedSites: [try site("b.com"), try site("a.com")])
        #expect(try fragment(settings, "disabledSites") == #"["a.com","b.com"]"#)
    }

    @Test("links and paused domains are written as objects")
    func encodesObjects() throws {
        let settings = GestoSettings(blockedSites: [
            try site("z.com", "/p", paused: true),
            try site("y.com", "/watch"),
            try site("n.org", paused: true),
            try site("a.com"),
        ])
        #expect(try fragment(settings, "disabledSites")
            == #"["a.com",{"host":"n.org","paused":true},{"host":"y.com","path":"/watch"},{"host":"z.com","path":"/p","paused":true}]"#)
    }

    @Test("apps are written in order, with paused only when true")
    func encodesApps() throws {
        let settings = GestoSettings(blockedApps: [try app("com.x.a"), try app("com.x.b", paused: true)])
        #expect(try fragment(settings, "disabledApps")
            == #"[{"bundleIdentifier":"com.x.a","name":"COM.X.A"},{"bundleIdentifier":"com.x.b","name":"COM.X.B","paused":true}]"#)
    }

    @Test("settings without entries still write empty arrays")
    func encodesEmpty() throws {
        #expect(try fragment(.default, "disabledSites") == "[]")
        #expect(try fragment(.default, "disabledApps") == "[]")
    }

    @Test("a file an older version could have written is written back unchanged")
    func legacyFileRoundTrip() throws {
        let settings = decode(#"{"disabledSites":["x.com"]}"#)
        #expect(try fragment(settings, "disabledSites") == #"["x.com"]"#)
    }

    @Test("encoding and decoding keeps links, paused entries and order")
    func roundTrip() throws {
        let original = GestoSettings(
            blockedSites: [try site("a.com"), try site("b.com", paused: true), try site("c.com", "/x/y"), try site("d.com", "/q", paused: true)],
            blockedApps: [try app("com.x.b", paused: true), try app("com.x.a")]
        )
        let decoded = GestoSettings.decoded(from: try original.encodedData())
        #expect(decoded.blockedSites == original.blockedSites)
        #expect(decoded.blockedApps == original.blockedApps)
    }

    // MARK: Views and init

    @Test("disabledSites only lists active domains")
    func disabledSitesView() throws {
        let settings = GestoSettings(blockedSites: [
            try site("a.com"), try site("b.com", paused: true), try site("c.com", "/x"),
        ])
        #expect(settings.disabledSites == ["a.com"])
    }

    @Test("disabledApps only lists active apps in order")
    func disabledAppsView() throws {
        let settings = GestoSettings(blockedApps: [try app("com.x.b"), try app("com.x.p", paused: true), try app("com.x.a")])
        #expect(settings.disabledApps.map(\.bundleIdentifier) == ["com.x.b", "com.x.a"])
    }

    @Test("blockedSites come first and disabledSites are added as active domains")
    func initMergesSites() throws {
        let settings = GestoSettings(
            disabledSites: ["a.com", "WWW.b.com", "not a host"],
            blockedSites: [try site("a.com", paused: true), try site("c.com", "/x")]
        )
        let expected = [try site("a.com", paused: true), try site("b.com"), try site("c.com", "/x")]
        #expect(settings.blockedSites == expected)
    }

    @Test("blockedApps come first and disabledApps are added as active apps")
    func initMergesApps() throws {
        let plain = try app("com.x.a").app
        let upper = try #require(LauncherApp(bundleIdentifier: "COM.X.B", name: "B"))
        let lower = try #require(LauncherApp(bundleIdentifier: "com.x.b", name: "b"))
        let settings = GestoSettings(
            disabledApps: [plain, lower],
            blockedApps: [BlockedAppEntry(app: upper, isPaused: true)]
        )
        #expect(settings.blockedApps == [BlockedAppEntry(app: upper, isPaused: true), BlockedAppEntry(app: plain)])
    }

    @Test("disableSite and enableSite work on the exact domain entry")
    func disableAndEnableSite() throws {
        var settings = GestoSettings(blockedSites: [try site("a.com", paused: true), try site("a.com", "/x")])
        #expect(settings.disableSite("www.a.com") == "a.com")
        let expected = [try site("a.com"), try site("a.com", "/x")]
        #expect(settings.blockedSites == expected)
        #expect(settings.disableSite("b.com") == "b.com")
        #expect(settings.blockedSites.map(\.site.displayName) == ["a.com", "a.com/x", "b.com"])
        #expect(settings.disableSite("not a host") == nil)
        settings.enableSite("a.com")
        #expect(settings.blockedSites.map(\.site.displayName) == ["a.com/x", "b.com"])
    }

    @Test("duplicates with different pause state keep the first one, in either order")
    func duplicatesKeepFirstPauseState() throws {
        let pausedFirst = decode(#"{"disabledSites":[{"host":"a.com","paused":true},"a.com"]}"#)
        let expectedPausedFirst = [try site("a.com", paused: true)]
        #expect(pausedFirst.blockedSites == expectedPausedFirst)
        let activeFirst = decode(#"{"disabledSites":["a.com",{"host":"a.com","paused":true}]}"#)
        let expectedActiveFirst = [try site("a.com")]
        #expect(activeFirst.blockedSites == expectedActiveFirst)
    }

    @Test("links that normalize to the same entry collapse")
    func duplicateNormalizedLinks() throws {
        let settings = decode(#"{"disabledSites":[{"host":"A.com","path":"/x/../y"},{"host":"a.com","path":"/y"}]}"#)
        let expected = [try site("a.com", "/y")]
        #expect(settings.blockedSites == expected)
    }

    @Test("bracketed IPv6 hosts decode and survive a round trip")
    func bracketedIPv6() throws {
        let settings = decode(#"{"disabledSites":["[::1]",{"host":"[fe80::1]","path":"/a"}]}"#)
        let expected = [try site("::1"), try site("fe80::1", "/a")]
        #expect(settings.blockedSites == expected)
        let decoded = GestoSettings.decoded(from: try settings.encodedData())
        #expect(decoded.blockedSites == settings.blockedSites)
    }

    @Test("a stored path over the limit is dropped, one at the limit is kept")
    func storedPathLimit() throws {
        let atLimit = "/" + String(repeating: "a", count: BlockedSite.maximumPathLength - 1)
        let json = #"{"disabledSites":[{"host":"a.com","path":"\#(atLimit)"},{"host":"b.com","path":"\#(atLimit)a"}]}"#
        #expect(decode(json).blockedSites.map(\.site.host) == ["a.com"])
    }

    @Test("more than the maximum number of entries is cut when decoding")
    func entryCapOnDecode() {
        let entries = (0..<(GestoSettings.maximumBlockedSites + 50)).map { #"{"host":"a.com","path":"/p\#($0)"}"# }
        let settings = decode(#"{"disabledSites":[\#(entries.joined(separator: ","))]}"#)
        #expect(settings.blockedSites.count == GestoSettings.maximumBlockedSites)
    }
}
