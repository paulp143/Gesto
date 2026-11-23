import Foundation
import Testing
@testable import GestoCore

/// Loader for the GitHub response files in `ReleaseFixtures/`.
enum ReleaseFixtureFiles {
    static func data(_ name: String) throws -> Data {
        guard let directory = Bundle.module.url(forResource: "ReleaseFixtures", withExtension: nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Data(contentsOf: directory.appendingPathComponent(name))
    }
}

@Suite("ReleaseFeed")
struct ReleaseFeedTests {
    private func parse(_ fixture: String) throws -> ReleaseFeedParseResult {
        ReleaseFeed.parse(try ReleaseFixtureFiles.data(fixture))
    }

    private func release(_ tag: String) throws -> ReleaseFeedParseResult {
        let version = try #require(ReleaseVersion(tag))
        let url = try #require(URL(string: "https://github.com/paulp143/Gesto/releases/tag/v\(version)"))
        return .release(ReleaseInfo(version: version, pageURL: url))
    }

    @Test func latestValid() throws {
        #expect(try parse("latest_valid.json") == release("0.2.0"))
    }

    @Test func prereleaseIgnored() throws {
        #expect(try parse("latest_prerelease.json") == .noEligibleRelease)
    }

    @Test func draftIgnored() throws {
        #expect(try parse("latest_draft.json") == .noEligibleRelease)
    }

    @Test func mixedPicksNewestStable() throws {
        #expect(try parse("releases_mixed.json") == release("0.2.0"))
    }

    @Test func truncatedIsInvalid() throws {
        #expect(try parse("broken_truncated.json") == .invalid)
    }

    @Test func scalarIsInvalid() throws {
        #expect(try parse("not_object.json") == .invalid)
    }

    @Test func missingTagSkipped() throws {
        #expect(try parse("missing_tag.json") == .noEligibleRelease)
    }

    @Test func foreignHtmlURLIsIgnored() throws {
        #expect(try parse("foreign_html_url.json") == release("0.2.0"))
    }

    @Test func mistypedFlagSkipped() throws {
        #expect(try parse("mistyped_flags.json") == .noEligibleRelease)
    }

    @Test func unknownFieldsTolerated() throws {
        #expect(try parse("unknown_fields.json") == release("0.2.0"))
    }

    @Test func emptyArray() {
        #expect(ReleaseFeed.parse(Data("[]".utf8)) == .noEligibleRelease)
    }

    @Test func emptyDataIsInvalid() {
        #expect(ReleaseFeed.parse(Data()) == .invalid)
    }

    @Test func oversizedIsInvalid() {
        let data = Data(repeating: 0x20, count: ReleaseFeed.maximumResponseBytes + 1)
        #expect(ReleaseFeed.parse(data) == .invalid)
    }

    @Test("html_url never decides where the page URL points", arguments: [
        "http://github.com/paulp143/Gesto/releases/tag/v1.0.0",
        "https://github.com.evil.example/x",
        "https://user@github.com/x",
        "https://github.com/evil/Gesto/releases/download/v1.0.0/Gesto.dmg",
        "https://%67ithub.com/x",
        "null",
    ])
    func htmlURLIsNeverUsed(_ htmlURL: String) throws {
        let json = #"{"tag_name":"v1.0.0","html_url":"\#(htmlURL)"}"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == (try release("1.0.0")))
    }

    @Test func missingHtmlURLIsFine() throws {
        #expect(ReleaseFeed.parse(Data(#"{"tag_name":"v1.0.0"}"#.utf8)) == (try release("1.0.0")))
    }

    @Test func pageURLIsPinnedToThisRepository() throws {
        let version = try #require(ReleaseVersion("1.2.3"))
        #expect(ReleaseFeed.pageURL(for: version)?.absoluteString == "https://github.com/paulp143/Gesto/releases/tag/v1.2.3")
    }

    @Test func newerEntryAfterOlderOneWins() throws {
        let json = """
        [{"tag_name":"v0.1.0"},{"tag_name":"v0.3.0"},{"tag_name":"v0.2.0"}]
        """
        #expect(ReleaseFeed.parse(Data(json.utf8)) == (try release("0.3.0")))
    }

    @Test func olderEntryAfterNewerOneLoses() throws {
        let json = #"[{"tag_name":"v0.3.0"},{"tag_name":"v0.1.0"}]"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == (try release("0.3.0")))
    }

    @Test func duplicateVersionsCollapseToOneResult() throws {
        let json = #"[{"tag_name":"v1.0.0"},{"tag_name":"1.0.0"}]"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == (try release("1.0.0")))
    }

    @Test("a flag of the wrong type drops the entry", arguments: [
        #"{"tag_name":"v1.0.0","draft":"no"}"#,
        #"{"tag_name":"v1.0.0","prerelease":1}"#,
        #"{"tag_name":"v1.0.0","draft":[true]}"#,
    ])
    func wrongTypedFlagDropsEntry(_ json: String) {
        #expect(ReleaseFeed.parse(Data(json.utf8)) == .noEligibleRelease)
    }

    @Test func nullFlagsCountAsFalse() throws {
        let json = #"{"tag_name":"v1.0.0","draft":null,"prerelease":null}"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == (try release("1.0.0")))
    }

    @Test("top-level values that are not objects or arrays are invalid", arguments: ["null", #""x""#, "true"])
    func scalarTopLevelIsInvalid(_ json: String) {
        #expect(ReleaseFeed.parse(Data(json.utf8)) == .invalid)
    }

    @Test func nonObjectElementsAreSkipped() throws {
        let json = #"[1,null,"x",{"tag_name":"v0.2.0"}]"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == (try release("0.2.0")))
    }

    @Test func repositorySlugDecidesThePageURL() throws {
        let version = try #require(ReleaseVersion("1.2.3"))
        let page = try #require(ReleaseFeed.pageURL(for: version))
        #expect(page.absoluteString == "https://github.com/\(ReleaseFeed.repositorySlug)/releases/tag/v1.2.3")
    }

    @Test func bodyOfExactlyTheMaximumSizeIsStillParsed() throws {
        let json = #"{"tag_name":"v1.0.0"}"#
        let padding = String(repeating: " ", count: ReleaseFeed.maximumResponseBytes - json.utf8.count)
        let data = Data((json + padding).utf8)
        #expect(data.count == ReleaseFeed.maximumResponseBytes)
        #expect(ReleaseFeed.parse(data) == (try release("1.0.0")))
    }

    @Test("a tag_name of the wrong type or with stray characters drops the entry", arguments: [
        #"{"tag_name":1}"#,
        #"{"tag_name":null}"#,
        #"{"tag_name":["v1.0.0"]}"#,
        #"{"tag_name":" v1.0.0"}"#,
        #"{"tag_name":"v1.0.0 "}"#,
    ])
    func wrongTypedOrPaddedTagDropsEntry(_ json: String) {
        #expect(ReleaseFeed.parse(Data(json.utf8)) == .noEligibleRelease)
    }

    @Test func arrayOfOnlyDraftsAndPrereleasesHasNoEligibleRelease() {
        let json = #"[{"tag_name":"v1.0.0","draft":true},{"tag_name":"v2.0.0","prerelease":true}]"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == .noEligibleRelease)
    }

    @Test("very deep nesting is invalid and does not crash", arguments: ["[", #"{"a":"#])
    func deepNestingIsInvalid(_ opener: String) {
        let data = Data(String(repeating: opener, count: 100_000).utf8)
        #expect(ReleaseFeed.parse(data) == .invalid)
    }

    @Test func nestingAtTheLimitIsStillParsed() throws {
        let depth = ReleaseFeed.maximumNestingDepth
        let json = String(repeating: "[", count: depth - 1) + #"{"tag_name":"v1.0.0"}"# + String(repeating: "]", count: depth - 1)
        // Nested arrays are not release entries, so nothing is eligible; the point is that it is not rejected.
        #expect(ReleaseFeed.parse(Data(json.utf8)) == .noEligibleRelease)
        let tooDeep = String(repeating: "[", count: depth + 1) + String(repeating: "]", count: depth + 1)
        #expect(ReleaseFeed.parse(Data(tooDeep.utf8)) == .invalid)
    }

    @Test("brackets inside strings do not count as nesting")
    func bracketsInStringsAreIgnored() throws {
        let noise = String(repeating: "[", count: 500) + #"\"\\"# + String(repeating: "{", count: 500)
        let json = #"{"tag_name":"v1.0.0","note":"\#(noise)"}"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == (try release("1.0.0")))
    }
}
