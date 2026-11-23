import Foundation
import GestoCore

/// URLSession transport for the opt-in update check (issue #133). It makes one GET request to GitHub's
/// "latest release" endpoint. Each check uses its own ephemeral session: no cache, no cookies, no
/// credentials, no redirects, and the session is released right after the request. Nothing is logged:
/// neither the URL nor the response.
struct GitHubReleaseFeedTransport: ReleaseFeedTransport {
    typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    /// Built from `ReleaseFeed.repositorySlug`, like the release page URL; the force unwrap cannot fail for
    /// a slug of the form "owner/name".
    static let latestReleaseURL = URL(string: "https://api.github.com/repos/\(ReleaseFeed.repositorySlug)/releases/latest")!
    static let requestTimeoutSeconds: TimeInterval = 15
    static let resourceTimeoutSeconds: TimeInterval = 30

    let request: URLRequest
    private let fetch: Fetch

    /// `appVersion` comes from `AppVersion.shortVersion(in:)`. The User-Agent is "Gesto/<version>", or
    /// "Gesto" without a version; it is the only identifier sent.
    init(appVersion: String?, fetch: @escaping Fetch = GitHubReleaseFeedTransport.fetchWithEphemeralSession) {
        let userAgent = appVersion.map { "Gesto/\($0)" } ?? "Gesto"
        self.request = Self.makeRequest(userAgent: userAgent)
        self.fetch = fetch
    }

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        let (data, response) = try await fetch(request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        let remaining = http.value(forHTTPHeaderField: "x-ratelimit-remaining").flatMap {
            Int($0.trimmingCharacters(in: .whitespaces))
        }
        return ReleaseFeedResponse(statusCode: http.statusCode, body: data, rateLimitRemaining: remaining)
    }

    /// GET with the GitHub JSON media type, no cache and no cookies.
    static func makeRequest(userAgent: String) -> URLRequest {
        var request = URLRequest(
            url: latestReleaseURL,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: requestTimeoutSeconds
        )
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        return request
    }

    /// An ephemeral configuration that stores nothing and does not wait for connectivity.
    static func makeSessionConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = requestTimeoutSeconds
        configuration.timeoutIntervalForResource = resourceTimeoutSeconds
        return configuration
    }

    /// A session with `makeSessionConfiguration()` that refuses redirects. The caller invalidates it.
    static func makeSession() -> URLSession {
        URLSession(configuration: makeSessionConfiguration(), delegate: NoRedirectDelegate(), delegateQueue: nil)
    }

    /// One session per check; it is invalidated as soon as the request ends.
    @Sendable
    static func fetchWithEphemeralSession(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let session = makeSession()
        defer { session.finishTasksAndInvalidate() }
        return try await session.data(for: request)
    }
}

/// Refuses every redirect, so the one request really goes to api.github.com only. The 3xx answer comes
/// back as a normal response, which the update check reports as an unexpected response.
final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
