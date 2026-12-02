import Foundation
import GestoCore

/// URLSession transport for the opt-in update check (issue #133). It makes one GET request to GitHub's
/// "latest release" endpoint. Each check uses its own ephemeral session: no cache, no cookies, no
/// credentials, no redirects, a response body capped at 1 MiB, and the session is released right after the
/// request. Nothing is logged: neither the URL nor the response.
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
        self.request = Self.makeRequest(userAgent: Self.userAgent(appVersion: appVersion))
        self.fetch = fetch
    }

    /// "Gesto/<version>", or "Gesto" without a version. The only identifier Gesto sends; the update download
    /// uses the same one.
    static func userAgent(appVersion: String?) -> String {
        appVersion.map { "Gesto/\($0)" } ?? "Gesto"
    }

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        let (data, response) = try await fetch(request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        let remaining = http.value(forHTTPHeaderField: "x-ratelimit-remaining").flatMap {
            Int($0.trimmingCharacters(in: .whitespaces))
        }
        let hasRetryAfter = http.value(forHTTPHeaderField: "retry-after") != nil
        return ReleaseFeedResponse(
            statusCode: http.statusCode, body: data, rateLimitRemaining: remaining, hasRetryAfter: hasRetryAfter
        )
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

    /// A session that refuses redirects. The caller invalidates it. The default configuration is
    /// `makeSessionConfiguration()`; tests pass one with a stub protocol.
    static func makeSession(configuration: URLSessionConfiguration = makeSessionConfiguration()) -> URLSession {
        URLSession(configuration: configuration, delegate: NoRedirectDelegate(), delegateQueue: nil)
    }

    /// One session per check; it is invalidated as soon as the request ends.
    @Sendable
    static func fetchWithEphemeralSession(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await fetch(request, configuration: makeSessionConfiguration())
    }

    /// Reads the body only for a 200 answer, since the outcome of every other status does not depend on it,
    /// and only if the server does not announce more than `ReleaseFeed.maximumResponseBytes` up front. In
    /// those cases the body stays empty, which `ReleaseFeed.parse` rejects as invalid. Otherwise it reads up
    /// to `maximumResponseBytes + 1` bytes, then stops and cancels the request. A longer body is therefore
    /// never held in memory; `ReleaseFeed.parse` rejects what it gets because it is over the limit.
    static func fetch(
        _ request: URLRequest,
        configuration: URLSessionConfiguration
    ) async throws -> (Data, URLResponse) {
        let session = makeSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        let limit = ReleaseFeed.maximumResponseBytes
        var body = Data()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.expectedContentLength <= Int64(limit)
        else { return (body, response) }
        for try await byte in bytes {
            body.append(byte)
            if body.count > limit { break }
        }
        return (body, response)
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
