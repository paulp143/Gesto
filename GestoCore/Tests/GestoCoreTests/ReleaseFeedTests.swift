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

    /// A release with `assets` as raw JSON, for the cases that are easier to write inline than as files.
    private func release(tag: String = "v1.2.3", assets: String) -> Data {
        Data(#"{"tag_name":"\#(tag)","draft":false,"prerelease":false,"assets":\#(assets)}"#.utf8)
    }

    private func archive(of result: ReleaseFeedParseResult) -> ReleaseAsset? {
        if case .release(let info) = result { return info.installArchive }
        return nil
    }

    private func isRelease(_ result: ReleaseFeedParseResult) -> Bool {
        if case .release = result { return true }
        return false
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
        #expect(try ReleaseFeed.parse(Data(json.utf8)) == release("1.0.0"))
    }

    @Test func missingHtmlURLIsFine() throws {
        #expect(try ReleaseFeed.parse(Data(#"{"tag_name":"v1.0.0"}"#.utf8)) == release("1.0.0"))
    }

    @Test func pageURLIsPinnedToThisRepository() throws {
        let version = try #require(ReleaseVersion("1.2.3"))
        #expect(ReleaseFeed.pageURL(for: version)?.absoluteString == "https://github.com/paulp143/Gesto/releases/tag/v1.2.3")
    }

    @Test func newerEntryAfterOlderOneWins() throws {
        let json = """
        [{"tag_name":"v0.1.0"},{"tag_name":"v0.3.0"},{"tag_name":"v0.2.0"}]
        """
        #expect(try ReleaseFeed.parse(Data(json.utf8)) == release("0.3.0"))
    }

    @Test func olderEntryAfterNewerOneLoses() throws {
        let json = #"[{"tag_name":"v0.3.0"},{"tag_name":"v0.1.0"}]"#
        #expect(try ReleaseFeed.parse(Data(json.utf8)) == release("0.3.0"))
    }

    @Test func duplicateVersionsCollapseToOneResult() throws {
        let json = #"[{"tag_name":"v1.0.0"},{"tag_name":"1.0.0"}]"#
        #expect(try ReleaseFeed.parse(Data(json.utf8)) == release("1.0.0"))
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
        #expect(try ReleaseFeed.parse(Data(json.utf8)) == release("1.0.0"))
    }

    @Test("top-level values that are not objects or arrays are invalid", arguments: ["null", #""x""#, "true"])
    func scalarTopLevelIsInvalid(_ json: String) {
        #expect(ReleaseFeed.parse(Data(json.utf8)) == .invalid)
    }

    @Test func nonObjectElementsAreSkipped() throws {
        let json = #"[1,null,"x",{"tag_name":"v0.2.0"}]"#
        #expect(try ReleaseFeed.parse(Data(json.utf8)) == release("0.2.0"))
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
        #expect(try ReleaseFeed.parse(data) == release("1.0.0"))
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
        #expect(try ReleaseFeed.parse(Data(json.utf8)) == release("1.0.0"))
    }

    // MARK: Update archive (issue #192)

    @Test func archiveIsReadFromTheMatchingAsset() throws {
        #expect(archive(of: try parse("latest_with_zip.json")) == ReleaseAsset(id: 13, size: 2_500_000))
    }

    @Test func releaseWithoutArchiveStillCounts() throws {
        // The disk image alone is not an install archive, but the release is still found.
        let result = try parse("latest_valid.json")
        #expect(isRelease(result))
        #expect(archive(of: result) == nil)
    }

    @Test func archiveWithAnotherVersionInItsNameIsIgnored() throws {
        let result = try parse("zip_wrong_version_name.json")
        #expect(isRelease(result))
        #expect(archive(of: result) == nil)
    }

    @Test func duplicateArchiveIsAmbiguous() throws {
        let result = try parse("zip_duplicate.json")
        #expect(isRelease(result))
        #expect(archive(of: result) == nil)
    }

    @Test func archiveAboveTheCapIsIgnored() throws {
        let result = try parse("zip_too_large.json")
        #expect(isRelease(result))
        #expect(archive(of: result) == nil)
    }

    @Test func assetsThatAreNotAnArrayAreIgnored() throws {
        let result = try parse("assets_not_array.json")
        #expect(isRelease(result))
        #expect(archive(of: result) == nil)
    }

    @Test func mistypedArchiveFieldsAreIgnored() throws {
        // 1.2.3 has a string id, 1.2.4 a negative size, 1.2.5 the state "new"; 1.2.5 is the newest release.
        let result = try parse("zip_mistyped.json")
        let expected = try release("1.2.5")
        #expect(result == expected)
        #expect(archive(of: result) == nil)
    }

    @Test func eachMistypedFieldAloneIsIgnored() {
        let name = #""name":"Gesto-1.2.3.zip""#
        let variants = [
            #"[{"id":"13",\#(name),"size":10,"state":"uploaded"}]"#,
            #"[{"id":13,\#(name),"size":"10","state":"uploaded"}]"#,
            #"[{"id":13,\#(name),"size":10,"state":5}]"#,
            #"[{"id":0,\#(name),"size":10,"state":"uploaded"}]"#,
            #"[{"id":-4,\#(name),"size":10,"state":"uploaded"}]"#,
            #"[{"id":13,\#(name),"size":0,"state":"uploaded"}]"#,
            #"[{"id":13,\#(name),"size":10}]"#,
            #"[{"id":13,"name":7,"size":10,"state":"uploaded"}]"#,
            #"["Gesto-1.2.3.zip", 3, null]"#,
        ]
        for assets in variants {
            let result = ReleaseFeed.parse(release(assets: assets))
            #expect(isRelease(result), "release kept for \(assets)")
            #expect(archive(of: result) == nil, "archive ignored for \(assets)")
        }
    }

    @Test func archiveAtTheCapIsAccepted() {
        let assets = #"[{"id":13,"name":"Gesto-1.2.3.zip","size":52428800,"state":"uploaded"}]"#
        #expect(archive(of: ReleaseFeed.parse(release(assets: assets))) == ReleaseAsset(id: 13, size: 52_428_800))
    }

    @Test func newestReleaseBringsItsOwnArchive() throws {
        let result = try parse("releases_mixed_with_zip.json")
        #expect(archive(of: result) == ReleaseAsset(id: 21, size: 2_600_000))
    }

    @Test func archiveNameComesFromTheVersion() throws {
        let version = try #require(ReleaseVersion("1.2.3"))
        #expect(ReleaseFeed.installArchiveName(for: version) == "Gesto-1.2.3.zip")
        #expect(ReleaseFeed.maximumInstallArchiveBytes == 52_428_800)
    }
}

@Suite("ReleaseFeed Linux assets")
struct ReleaseFeedLinuxAssetTests {
    private func info(_ fixture: String) throws -> ReleaseInfo {
        let result = ReleaseFeed.parse(try ReleaseFixtureFiles.data(fixture))
        guard case .release(let info) = result else {
            Issue.record("\(fixture) is not a release")
            throw CocoaError(.fileReadCorruptFile)
        }
        return info
    }

    @Test func linuxArchiveAndSignatureAreReadFromTheRelease() throws {
        let release = try info("latest_with_linux_assets.json")
        #expect(release.linuxArchive == ReleaseAsset(id: 21, size: 20_000_000))
        #expect(release.linuxSignature == ReleaseAsset(id: 23, size: 566))
    }

    @Test func aDuplicateLinuxArchiveMeansNoLinuxArchive() throws {
        let release = try info("linux_duplicate.json")
        #expect(release.linuxArchive == nil)
        #expect(release.linuxSignature == ReleaseAsset(id: 23, size: 566))
    }

    @Test func aMissingSignatureLeavesTheArchiveButNoSignature() throws {
        let release = try info("linux_without_signature.json")
        #expect(release.linuxArchive == ReleaseAsset(id: 21, size: 20_000_000))
        #expect(release.linuxSignature == nil)
    }

    @Test func mistypedLinuxAssetsAreIgnored() throws {
        let release = try info("linux_mistyped.json")
        #expect(release.linuxArchive == nil)
        #expect(release.linuxSignature == nil)
    }

    @Test func aLinuxArchiveOverItsCapIsIgnored() throws {
        let release = try info("linux_too_large.json")
        #expect(release.linuxArchive == nil)
        #expect(release.linuxSignature == ReleaseAsset(id: 23, size: 566))
    }

    @Test func aSignatureOverItsCapIsIgnored() throws {
        let release = try info("linux_signature_too_large.json")
        #expect(release.linuxArchive == ReleaseAsset(id: 21, size: 20_000_000))
        #expect(release.linuxSignature == nil)
    }

    @Test func theZipIsUnchangedWhenLinuxAssetsExist() throws {
        let release = try info("latest_with_linux_assets.json")
        #expect(release.installArchive == ReleaseAsset(id: 13, size: 2_500_000))
        // Without Linux assets nothing changes for the zip, and the Linux fields stay empty.
        let plain = try info("latest_with_zip.json")
        #expect(plain.installArchive == ReleaseAsset(id: 13, size: 2_500_000))
        #expect(plain.linuxArchive == nil)
        #expect(plain.linuxSignature == nil)
    }

    @Test func linuxAssetNamesUseTheVersion() throws {
        let version = try #require(ReleaseVersion(major: 1, minor: 2, patch: 3))
        #expect(ReleaseFeed.linuxArchiveName(for: version) == "gesto-1.2.3-linux-amd64.tar.gz")
        #expect(ReleaseFeed.linuxSignatureName(for: version) == "gesto-1.2.3-linux-amd64.tar.gz.sig")
        #expect(ReleaseFeed.maximumLinuxArchiveBytes == 134_217_728)
        #expect(ReleaseFeed.maximumSignatureBytes == 8_192)
    }
}
