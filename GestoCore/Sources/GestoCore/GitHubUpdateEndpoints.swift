import Foundation // URL only; available on Linux via swift-corelibs-foundation.

/// GitHub request and redirect policy shared by the macOS and Linux updaters (issue #205). Pure: it holds the
/// hosts, the headers and the decisions, and no network code, so both platforms apply the same rules and the
/// rules are tested once.
public enum GitHubUpdateEndpoints {
    public static let apiHost = "api.github.com"

    /// Where GitHub's asset API redirects to. `release-assets.githubusercontent.com` is what it uses today;
    /// `objects.githubusercontent.com` is what it used before. Compared exactly, never by prefix or suffix.
    public static let allowedRedirectHosts: Set<String> = ["release-assets.githubusercontent.com", "objects.githubusercontent.com"]

    public static let apiVersion = "2022-11-28"

    /// Built from `ReleaseFeed.repositorySlug`, like the release page URL; the force unwrap cannot fail for
    /// a slug of the form "owner/name".
    public static let latestReleaseURL = URL(string: "https://\(apiHost)/repos/\(ReleaseFeed.repositorySlug)/releases/latest")!

    /// `https://api.github.com/repos/<owner>/<name>/releases/assets/<id>`; nil for an id of 0 or less.
    public static func assetURL(id: Int) -> URL? {
        guard id > 0 else { return nil }
        return URL(string: "https://\(apiHost)/repos/\(ReleaseFeed.repositorySlug)/releases/assets/\(id)")
    }

    /// "Gesto/<version>", or "Gesto" without a version. The only identifier Gesto sends; the update check and
    /// the update download use the same one.
    public static func userAgent(appVersion: String?) -> String {
        appVersion.map { "Gesto/\($0)" } ?? "Gesto"
    }

    /// Headers of the update check: the GitHub JSON media type, the API version and the User-Agent.
    public static func checkHeaders(userAgent: String) -> [String: String] {
        [
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": apiVersion,
            "User-Agent": userAgent,
        ]
    }

    /// Headers of the update download: the binary media type, the API version and the User-Agent.
    public static func downloadHeaders(userAgent: String) -> [String: String] {
        [
            "Accept": "application/octet-stream",
            "X-GitHub-Api-Version": apiVersion,
            "User-Agent": userAgent,
        ]
    }

    /// The only redirect that is followed: the first one, from `api.github.com` to HTTPS on an allowed host,
    /// on the default port and without user info. Hosts are compared case-insensitively and exactly.
    public static func isAllowedRedirect(from source: URL?, to target: URL?, redirectsSoFar: Int) -> Bool {
        guard redirectsSoFar == 0,
              source?.host?.lowercased() == apiHost,
              let target,
              target.scheme?.lowercased() == "https",
              let host = target.host?.lowercased(), allowedRedirectHosts.contains(host),
              target.port == nil || target.port == 443,
              target.user == nil, target.password == nil
        else { return false }
        return true
    }

    /// True for a 200 from `api.github.com` or an allowed storage host whose announced length, if any, equals
    /// the announced size of the asset. `expectedContentLength` is negative when the server announces none.
    public static func isAcceptedAssetResponse(
        statusCode: Int,
        host: String?,
        expectedContentLength: Int64,
        expectedSize: Int
    ) -> Bool {
        guard statusCode == 200,
              let host = host?.lowercased(),
              host == apiHost || allowedRedirectHosts.contains(host),
              expectedContentLength < 0 || expectedContentLength == Int64(expectedSize)
        else { return false }
        return true
    }

    /// True when the whole percent changed since the last report, or at the end: at most 101 reports.
    public static func shouldReport(received: Int, previous: Int, total: Int) -> Bool {
        if received == total { return true }
        let divisor = max(total, 1)
        return received * 100 / divisor != previous * 100 / divisor
    }
}
