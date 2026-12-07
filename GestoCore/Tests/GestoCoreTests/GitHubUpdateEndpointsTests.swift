import Foundation
import Testing
@testable import GestoCore

/// The GitHub request and redirect policy that the macOS and Linux updaters share (issue #205).
@Suite("GitHub update endpoints")
struct GitHubUpdateEndpointsTests {
    private func url(_ string: String) -> URL? { URL(string: string) }

    // MARK: constants and URLs

    @Test("the latest release URL is built from the repository slug")
    func latestReleaseURL() {
        #expect(GitHubUpdateEndpoints.latestReleaseURL.absoluteString
            == "https://api.github.com/repos/paulp143/Gesto/releases/latest")
    }

    @Test("the asset URL is built from the id; an id of 0 or less has none")
    func assetURLRejectsNonPositiveIDs() {
        #expect(GitHubUpdateEndpoints.assetURL(id: 42)?.absoluteString
            == "https://api.github.com/repos/paulp143/Gesto/releases/assets/42")
        #expect(GitHubUpdateEndpoints.assetURL(id: 0) == nil)
        #expect(GitHubUpdateEndpoints.assetURL(id: -1) == nil)
    }

    @Test("the User-Agent is Gesto/<version>, or Gesto without a version")
    func userAgent() {
        #expect(GitHubUpdateEndpoints.userAgent(appVersion: "1.2.3") == "Gesto/1.2.3")
        #expect(GitHubUpdateEndpoints.userAgent(appVersion: nil) == "Gesto")
    }

    // MARK: headers

    @Test("the update check sends the JSON media type, the API version and the User-Agent, nothing else")
    func checkHeaders() {
        #expect(GitHubUpdateEndpoints.checkHeaders(userAgent: "Gesto/1.2.3") == [
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "Gesto/1.2.3",
        ])
    }

    @Test("the download asks for the binary and carries only the API version and the User-Agent as identifiers")
    func downloadHeaders() {
        #expect(GitHubUpdateEndpoints.downloadHeaders(userAgent: "Gesto/1.2.3") == [
            "Accept": "application/octet-stream",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "Gesto/1.2.3",
        ])
    }

    // MARK: redirect rule

    @Test("the two GitHub storage hosts are allowed, once, over HTTPS, from api.github.com")
    func allowedRedirects() {
        let api = url("https://api.github.com/repos/paulp143/Gesto/releases/assets/13")
        for host in ["release-assets.githubusercontent.com", "objects.githubusercontent.com"] {
            let target = url("https://\(host)/path?x=1")
            #expect(GitHubUpdateEndpoints.isAllowedRedirect(from: api, to: target, redirectsSoFar: 0), "\(host)")
        }
        // The comparison ignores the case of the host.
        #expect(GitHubUpdateEndpoints.isAllowedRedirect(
            from: url("https://API.GitHub.com/x"), to: url("https://Release-Assets.GitHubUserContent.com/x"), redirectsSoFar: 0
        ))
        // Port 443 spelled out is the default port and fine.
        #expect(GitHubUpdateEndpoints.isAllowedRedirect(
            from: api, to: url("https://release-assets.githubusercontent.com:443/x"), redirectsSoFar: 0
        ))
    }

    @Test("only the first redirect to an allowed host is followed")
    func onlyTheFirstRedirectToAnAllowedHostIsFollowed() {
        let api = url("https://api.github.com/repos/paulp143/Gesto/releases/assets/13")
        let good = url("https://release-assets.githubusercontent.com/x")
        let refused: [(from: URL?, to: URL?, so: Int, why: String)] = [
            (api, url("http://release-assets.githubusercontent.com/x"), 0, "plain http"),
            (api, url("https://evil.example/x"), 0, "foreign host"),
            (api, url("https://objects.githubusercontent.com.evil.example/x"), 0, "host with an allowed prefix"),
            (api, url("https://evil-objects.githubusercontent.com/x"), 0, "another subdomain"),
            (api, url("https://githubusercontent.com/x"), 0, "the bare domain"),
            (api, url("https://release-assets.githubusercontent.com:8443/x"), 0, "another port"),
            (api, url("https://user:pass@release-assets.githubusercontent.com/x"), 0, "user info"),
            (api, good, 1, "a second redirect"),
            (url("https://github.com/x"), good, 0, "a source other than api.github.com"),
            (nil, good, 0, "no source"),
            (api, nil, 0, "no target"),
        ]
        for case_ in refused {
            #expect(
                !GitHubUpdateEndpoints.isAllowedRedirect(from: case_.from, to: case_.to, redirectsSoFar: case_.so),
                "refused: \(case_.why)"
            )
        }
    }

    // MARK: asset answer

    @Test("only a 200 from api.github.com or an allowed storage host with the announced length is accepted")
    func acceptedAssetResponses() {
        let accepted: [(status: Int, host: String?, length: Int64, why: String)] = [
            (200, "api.github.com", 1000, "api host, equal length"),
            (200, "API.GitHub.com", 1000, "api host in another case"),
            (200, "release-assets.githubusercontent.com", 1000, "storage host"),
            (200, "objects.githubusercontent.com", 1000, "older storage host"),
            (200, "release-assets.githubusercontent.com", -1, "unknown length"),
        ]
        for case_ in accepted {
            #expect(
                GitHubUpdateEndpoints.isAcceptedAssetResponse(
                    statusCode: case_.status, host: case_.host, expectedContentLength: case_.length, expectedSize: 1000
                ),
                "accepted: \(case_.why)"
            )
        }
        let rejected: [(status: Int, host: String?, length: Int64, why: String)] = [
            (302, "api.github.com", 1000, "a redirect that was refused"),
            (404, "api.github.com", 1000, "not found"),
            (200, "evil.example", 1000, "foreign host"),
            (200, nil, 1000, "no host"),
            (200, "release-assets.githubusercontent.com", 999, "shorter than announced"),
            (200, "release-assets.githubusercontent.com", 1001, "longer than announced"),
        ]
        for case_ in rejected {
            #expect(
                !GitHubUpdateEndpoints.isAcceptedAssetResponse(
                    statusCode: case_.status, host: case_.host, expectedContentLength: case_.length, expectedSize: 1000
                ),
                "rejected: \(case_.why)"
            )
        }
    }

    // MARK: progress

    @Test("progress is reported when the whole percent changes, and at the end")
    func progressIsReportedPerPercent() {
        #expect(GitHubUpdateEndpoints.shouldReport(received: 1000, previous: 500, total: 1000))
        #expect(GitHubUpdateEndpoints.shouldReport(received: 5, previous: 0, total: 1000) == false)
        #expect(GitHubUpdateEndpoints.shouldReport(received: 20, previous: 0, total: 1000))
        #expect(GitHubUpdateEndpoints.shouldReport(received: 100, previous: 0, total: 1000))
        #expect(GitHubUpdateEndpoints.shouldReport(received: 105, previous: 100, total: 1000) == false)
        // A total of 0 does not divide by zero.
        #expect(GitHubUpdateEndpoints.shouldReport(received: 0, previous: 0, total: 0))
    }
}
