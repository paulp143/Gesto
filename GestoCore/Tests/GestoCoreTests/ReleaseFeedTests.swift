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

    @Test func foreignHostSkipped() throws {
        #expect(try parse("foreign_html_url.json") == .noEligibleRelease)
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

    @Test func httpPageRejected() {
        let json = #"{"tag_name":"v1.0.0","html_url":"http://github.com/paulp143/Gesto/releases/tag/v1.0.0"}"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == .noEligibleRelease)
    }

    @Test func lookalikeHostRejected() {
        let json = #"{"tag_name":"v1.0.0","html_url":"https://github.com.evil.example/x"}"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == .noEligibleRelease)
    }

    @Test func credentialsInURLRejected() {
        let json = #"{"tag_name":"v1.0.0","html_url":"https://user@github.com/x"}"#
        #expect(ReleaseFeed.parse(Data(json.utf8)) == .noEligibleRelease)
    }

    @Test func tieKeepsFirst() throws {
        let json = """
        [{"tag_name":"v1.0.0","html_url":"https://github.com/a/first"},
         {"tag_name":"1.0.0","html_url":"https://github.com/a/second"}]
        """
        let result = ReleaseFeed.parse(Data(json.utf8))
        guard case .release(let info) = result else {
            Issue.record("expected a release, got \(result)")
            return
        }
        #expect(info.pageURL.absoluteString == "https://github.com/a/first")
    }
}
