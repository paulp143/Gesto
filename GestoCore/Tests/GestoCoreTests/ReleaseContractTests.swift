import Foundation
import Testing
@testable import GestoCore

/// The file names, size caps and GitHub fields that older Gesto versions rely on to find and accept an
/// update (issue #273). Changing any of them leaves installed versions without an update path, so they are a
/// public interface from 1.0 on (dev-docs/public-interface.md §5).
@Suite("Release contract (issue #273)")
struct ReleaseContractTests {
    @Test("asset names are built from the version")
    func assetNames() throws {
        for text in ["1.0.0", "12.34.56"] {
            let version = try #require(ReleaseVersion(text))
            #expect(ReleaseFeed.installArchiveName(for: version) == "Gesto-\(text).zip")
            #expect(ReleaseFeed.linuxArchiveName(for: version) == "gesto-\(text)-linux-amd64.tar.gz")
            #expect(ReleaseFeed.linuxSignatureName(for: version) == "gesto-\(text)-linux-amd64.tar.gz.sig")
            #expect(ReleaseFeed.pageURL(for: version)?.absoluteString == "https://github.com/paulp143/Gesto/releases/tag/v\(text)")
        }
    }

    @Test("size and depth limits are stable")
    func limits() {
        #expect(ReleaseFeed.maximumInstallArchiveBytes == 52_428_800)
        #expect(ReleaseFeed.maximumLinuxArchiveBytes == 134_217_728)
        #expect(ReleaseFeed.maximumSignatureBytes == 8_192)
        #expect(ReleaseFeed.maximumResponseBytes == 1_048_576)
        #expect(ReleaseFeed.maximumNestingDepth == 64)
    }

    @Test("the repository and the allowed hosts are stable")
    func endpoints() {
        #expect(ReleaseFeed.repositorySlug == "paulp143/Gesto")
        #expect(GitHubUpdateEndpoints.apiHost == "api.github.com")
        #expect(GitHubUpdateEndpoints.allowedRedirectHosts == ["release-assets.githubusercontent.com", "objects.githubusercontent.com"])
        #expect(GitHubUpdateEndpoints.latestReleaseURL.absoluteString == "https://api.github.com/repos/paulp143/Gesto/releases/latest")
        #expect(GitHubUpdateEndpoints.assetURL(id: 7)?.absoluteString == "https://api.github.com/repos/paulp143/Gesto/releases/assets/7")
    }

    @Test("the real response of release 0.7.0 is still understood")
    func parsesRealV070Response() throws {
        let data = try CompatibilityFixtureFiles.data("release-feed/github-release-v0.7.0.json")
        guard case .release(let info) = ReleaseFeed.parse(data) else {
            Issue.record("the 0.7.0 response is not a release")
            return
        }
        #expect(info.version == ReleaseVersion("0.7.0"))
        #expect(info.pageURL.absoluteString == "https://github.com/paulp143/Gesto/releases/tag/v0.7.0")
        #expect(info.installArchive == ReleaseAsset(id: 887038775, size: 5_087_521))
        #expect(info.linuxArchive == ReleaseAsset(id: 887038821, size: 90_346_586))
        #expect(info.linuxSignature == ReleaseAsset(id: 887038871, size: 119))
    }
}
