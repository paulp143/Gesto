import Foundation
import GestoCore
import Testing

/// Records the requests a fake fetch function receives.
private actor RequestRecorder {
    private(set) var requests: [URLRequest] = []

    func record(_ request: URLRequest) {
        requests.append(request)
    }
}

private struct TestFailure: Error {}

private func httpResponse(status: Int, headers: [String: String] = [:]) -> URLResponse {
    HTTPURLResponse(
        url: GitHubReleaseFeedTransport.latestReleaseURL,
        statusCode: status,
        httpVersion: "HTTP/1.1",
        headerFields: headers
    )!
}

@Suite("GitHub release transport")
struct GitHubReleaseFeedTransportTests {
    @Test("the request is a GET to the latest release endpoint")
    func requestIsGetToLatestRelease() async throws {
        let recorder = RequestRecorder()
        let transport = GitHubReleaseFeedTransport(appVersion: "1.2.3") { request in
            await recorder.record(request)
            return (Data(), httpResponse(status: 200))
        }
        _ = try await transport.fetchLatestRelease()
        let requests = await recorder.requests
        #expect(requests.count == 1)
        let request = try #require(requests.first)
        #expect(request.url?.absoluteString == "https://api.github.com/repos/paulp143/Gesto/releases/latest")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
        #expect(request.value(forHTTPHeaderField: "X-GitHub-Api-Version") == "2022-11-28")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Gesto/1.2.3")
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
        #expect(request.timeoutInterval == 15)
        #expect(request.httpShouldHandleCookies == false)
    }

    @Test("the endpoint is derived from the shared repository slug")
    func endpointUsesTheRepositorySlug() {
        #expect(GitHubReleaseFeedTransport.latestReleaseURL.absoluteString
            == "https://api.github.com/repos/\(ReleaseFeed.repositorySlug)/releases/latest")
    }

    @Test("the User-Agent is just Gesto without a version")
    func userAgentWithoutVersion() {
        let transport = GitHubReleaseFeedTransport(appVersion: nil) { _ in (Data(), httpResponse(status: 200)) }
        #expect(transport.request.value(forHTTPHeaderField: "User-Agent") == "Gesto")
    }

    @Test("the session stores nothing")
    func sessionConfigurationStoresNothing() {
        let configuration = GitHubReleaseFeedTransport.makeSessionConfiguration()
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(configuration.httpShouldSetCookies == false)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.waitsForConnectivity == false)
        #expect(configuration.timeoutIntervalForRequest == 15)
        #expect(configuration.timeoutIntervalForResource == 30)
    }

    @Test("the real session stores nothing and refuses redirects")
    func makeSessionUsesTheStrictConfiguration() {
        let session = GitHubReleaseFeedTransport.makeSession()
        defer { session.invalidateAndCancel() }
        #expect(session.delegate is NoRedirectDelegate)
        #expect(session.configuration.urlCache == nil)
        #expect(session.configuration.httpCookieStorage == nil)
        #expect(session.configuration.httpCookieAcceptPolicy == .never)
        #expect(session.configuration.timeoutIntervalForRequest == 15)
    }

    @Test("a redirect is refused")
    func redirectIsRefused() async throws {
        let session = GitHubReleaseFeedTransport.makeSession()
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: GitHubReleaseFeedTransport.makeRequest(userAgent: "Gesto"))
        let response = try #require(HTTPURLResponse(
            url: GitHubReleaseFeedTransport.latestReleaseURL,
            statusCode: 301,
            httpVersion: "HTTP/1.1",
            headerFields: ["Location": "https://example.com/"]
        ))
        let target = URLRequest(url: try #require(URL(string: "https://example.com/")))
        let answer: URLRequest? = await withCheckedContinuation { continuation in
            NoRedirectDelegate().urlSession(
                session,
                task: task,
                willPerformHTTPRedirection: response,
                newRequest: target
            ) { continuation.resume(returning: $0) }
        }
        #expect(answer == nil)
    }

    @Test("status, body and rate limit are passed on")
    func mapsStatusAndRateLimit() async throws {
        let body = Data("{}".utf8)
        let transport = GitHubReleaseFeedTransport(appVersion: "1.0.0") { _ in
            (body, httpResponse(status: 403, headers: ["x-ratelimit-remaining": "0"]))
        }
        let response = try await transport.fetchLatestRelease()
        #expect(response == ReleaseFeedResponse(statusCode: 403, body: body, rateLimitRemaining: 0))
    }

    @Test("a rate limit header that is not a number is ignored")
    func badRateLimitHeader() async throws {
        let transport = GitHubReleaseFeedTransport(appVersion: "1.0.0") { _ in
            (Data(), httpResponse(status: 403, headers: ["x-ratelimit-remaining": "x"]))
        }
        #expect(try await transport.fetchLatestRelease().rateLimitRemaining == nil)
    }

    @Test("a missing rate limit header gives nil")
    func missingRateLimitHeader() async throws {
        let transport = GitHubReleaseFeedTransport(appVersion: "1.0.0") { _ in (Data(), httpResponse(status: 200)) }
        #expect(try await transport.fetchLatestRelease().rateLimitRemaining == nil)
    }

    @Test("a response that is not HTTP throws")
    func nonHTTPResponseThrows() async {
        let transport = GitHubReleaseFeedTransport(appVersion: "1.0.0") { request in
            (Data(), URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 0, textEncodingName: nil))
        }
        await #expect(throws: URLError.self) { try await transport.fetchLatestRelease() }
    }

    @Test("a fetch error is passed on")
    func fetchErrorPropagates() async {
        let transport = GitHubReleaseFeedTransport(appVersion: "1.0.0") { _ in throw TestFailure() }
        await #expect(throws: TestFailure.self) { try await transport.fetchLatestRelease() }
    }
}
