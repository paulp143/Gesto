import Foundation
import GestoCore
import os
import Testing

/// What the stub answers for a request.
private struct StubReply: Sendable {
    var status: Int
    var headers: [String: String] = [:]
    var body = Data()
    /// If set, the request fails with this error instead of getting an answer (offline, timeout).
    var failure: URLError.Code?
}

/// Stands in for the network below a real `URLSession`: it records the requests that reach it and answers
/// with the reply of the installed handler. A 3xx reply with a `Location` header is first offered to the
/// session as a redirect, like a real HTTP stack does. If the session refuses it, the reply is delivered
/// as the final answer.
private final class StubURLProtocol: URLProtocol {
    private struct State {
        var handler: (@Sendable (URLRequest) -> StubReply)?
        var requests: [URLRequest] = []
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    static func install(_ handler: @escaping @Sendable (URLRequest) -> StubReply) {
        state.withLock { $0 = State(handler: handler) }
    }

    static var requests: [URLRequest] {
        state.withLock { $0.requests }
    }

    static func configuration() -> URLSessionConfiguration {
        let configuration = GitHubReleaseFeedTransport.makeSessionConfiguration()
        configuration.protocolClasses = [StubURLProtocol.self]
        return configuration
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let request = self.request
        let reply = Self.state.withLock { state -> StubReply in
            state.requests.append(request)
            return state.handler?(request) ?? StubReply(status: 500)
        }
        if let code = reply.failure {
            client?.urlProtocol(self, didFailWithError: URLError(code))
            return
        }
        guard let url = request.url,
              let response = HTTPURLResponse(
                url: url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: reply.headers
              )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        if (300..<400).contains(reply.status), let location = reply.headers["Location"].flatMap(URL.init(string:)) {
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: location), redirectResponse: response)
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// The transport through a real `URLSession` on top of `StubURLProtocol`. Serialized because the stub's
/// state is shared.
@Suite("GitHub release transport through a real session", .serialized)
struct GitHubReleaseFeedSessionTests {
    private func makeTransport() -> GitHubReleaseFeedTransport {
        GitHubReleaseFeedTransport(appVersion: "1.2.3") { request in
            try await GitHubReleaseFeedTransport.fetch(request, configuration: StubURLProtocol.configuration())
        }
    }

    @Test("a redirect is not followed: the 3xx answer comes back and only one request goes out")
    func redirectIsNotFollowed() async throws {
        StubURLProtocol.install { request in
            if request.url?.host == "api.github.com" {
                return StubReply(status: 302, headers: ["Location": "https://example.com/elsewhere"])
            }
            return StubReply(status: 200, body: Data(#"{"tag_name":"v9.9.9"}"#.utf8))
        }
        let response = try await makeTransport().fetchLatestRelease()
        #expect(response.statusCode == 302)
        let requests = StubURLProtocol.requests
        #expect(requests.count == 1)
        #expect(requests.allSatisfy { $0.url?.host == "api.github.com" })
        #expect(UpdateCheck.outcome(for: response, currentVersion: ReleaseVersion(major: 0, minor: 1, patch: 0)!)
            == .failed(.unexpectedResponse))
    }

    @Test("the request carries the User-Agent and no cookie or credential")
    func requestCarriesNoIdentifier() async throws {
        StubURLProtocol.install { _ in StubReply(status: 200, body: Data(#"{"tag_name":"v1.0.0"}"#.utf8)) }
        _ = try await makeTransport().fetchLatestRelease()
        let request = try #require(StubURLProtocol.requests.first)
        #expect(request.url?.absoluteString == "https://api.github.com/repos/paulp143/Gesto/releases/latest")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Gesto/1.2.3")
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    private let oldVersion = ReleaseVersion(major: 0, minor: 1, patch: 0)!

    /// One request through the real session, evaluated like the app does.
    private func outcome(for reply: StubReply) async throws -> UpdateCheckOutcome {
        StubURLProtocol.install { _ in reply }
        let response = try await makeTransport().fetchLatestRelease()
        return UpdateCheck.outcome(for: response, currentVersion: oldVersion)
    }

    @Test("status and rate limit header arrive through the session; the body of a non-200 answer is not read")
    func answerArrives() async throws {
        let body = Data(#"{"tag_name":"v1.0.0"}"#.utf8)
        StubURLProtocol.install { _ in StubReply(status: 403, headers: ["x-ratelimit-remaining": "0"], body: body) }
        let response = try await makeTransport().fetchLatestRelease()
        #expect(response == ReleaseFeedResponse(statusCode: 403, body: Data(), rateLimitRemaining: 0))
    }

    @Test("the body of a 200 answer arrives")
    func bodyOfSuccessArrives() async throws {
        let body = Data(#"{"tag_name":"v1.0.0"}"#.utf8)
        StubURLProtocol.install { _ in StubReply(status: 200, body: body) }
        let response = try await makeTransport().fetchLatestRelease()
        #expect(response.body == body)
    }

    @Test("404 is no published release")
    func notFoundThroughSession() async throws {
        #expect(try await outcome(for: StubReply(status: 404)) == .noPublishedRelease)
    }

    @Test("429 and 403 with no requests left are rate limited")
    func rateLimitThroughSession() async throws {
        #expect(try await outcome(for: StubReply(status: 429)) == .failed(.rateLimited))
        #expect(try await outcome(for: StubReply(status: 403, headers: ["x-ratelimit-remaining": "0"]))
            == .failed(.rateLimited))
    }

    @Test("403 with Retry-After is the secondary rate limit")
    func secondaryRateLimitThroughSession() async throws {
        #expect(try await outcome(for: StubReply(status: 403, headers: ["Retry-After": "60"]))
            == .failed(.rateLimited))
    }

    @Test("a plain 403 and a 503 are unexpected")
    func serverErrorsThroughSession() async throws {
        #expect(try await outcome(for: StubReply(status: 403)) == .failed(.unexpectedResponse))
        #expect(try await outcome(for: StubReply(status: 503)) == .failed(.unexpectedResponse))
    }

    @Test("a 200 on the last allowed request still delivers its answer")
    func successWithNoRequestsLeft() async throws {
        let reply = StubReply(
            status: 200, headers: ["x-ratelimit-remaining": "0"], body: Data(#"{"tag_name":"v1.0.0"}"#.utf8)
        )
        let result = try await outcome(for: reply)
        guard case .updateAvailable = result else {
            Issue.record("expected an update, got \(result)")
            return
        }
    }

    @Test("a 200 with an HTML body, like a captive portal, is unexpected")
    func htmlBodyIsUnexpected() async throws {
        let reply = StubReply(
            status: 200, headers: ["Content-Type": "text/html"], body: Data("<html>Login</html>".utf8)
        )
        #expect(try await outcome(for: reply) == .failed(.unexpectedResponse))
    }

    @Test("a body announced as too large is not read and is unexpected")
    func announcedOversizeIsNotRead() async throws {
        let size = ReleaseFeed.maximumResponseBytes + 1
        let reply = StubReply(
            status: 200,
            headers: ["Content-Length": String(size)],
            body: Data(repeating: 0x20, count: size)
        )
        StubURLProtocol.install { _ in reply }
        let response = try await makeTransport().fetchLatestRelease()
        #expect(response.body.isEmpty)
        #expect(UpdateCheck.outcome(for: response, currentVersion: oldVersion) == .failed(.unexpectedResponse))
    }

    @Test("offline errors reach the caller as URLError", arguments: [
        URLError.Code.notConnectedToInternet, .timedOut, .networkConnectionLost, .cannotFindHost,
    ])
    func offlineErrorsThrow(_ code: URLError.Code) async {
        StubURLProtocol.install { _ in StubReply(status: 0, failure: code) }
        do {
            _ = try await makeTransport().fetchLatestRelease()
            Issue.record("expected an error")
        } catch let error as URLError {
            #expect(error.code == code)
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }

    @MainActor
    @Test("an offline error ends in a network failure of the controller, and a later check recovers")
    func offlineThenRecovered() async {
        StubURLProtocol.install { _ in StubReply(status: 0, failure: .notConnectedToInternet) }
        let controller = UpdateCheckController(currentVersion: oldVersion, transport: makeTransport(), isEnabled: { true })
        await controller.checkNow()
        #expect(controller.state == .finished(.failed(.network)))
        StubURLProtocol.install { _ in StubReply(status: 200, body: Data(#"{"tag_name":"v0.1.0"}"#.utf8)) }
        await controller.checkNow()
        #expect(controller.state == .finished(.upToDate(oldVersion)))
    }

    @Test("the session never waits for connectivity and keeps the request timeouts")
    func sessionConfiguration() {
        let configuration = GitHubReleaseFeedTransport.makeSessionConfiguration()
        #expect(configuration.waitsForConnectivity == false)
        #expect(configuration.timeoutIntervalForRequest == 15)
        #expect(configuration.timeoutIntervalForResource == 30)
    }

    @Test("a body over the limit is cut off one byte past it and rejected")
    func oversizedBodyIsCutOff() async throws {
        let size = ReleaseFeed.maximumResponseBytes * 3
        StubURLProtocol.install { _ in StubReply(status: 200, body: Data(repeating: 0x20, count: size)) }
        let response = try await makeTransport().fetchLatestRelease()
        #expect(response.statusCode == 200)
        #expect(response.body.count == ReleaseFeed.maximumResponseBytes + 1)
        #expect(UpdateCheck.outcome(for: response, currentVersion: ReleaseVersion(major: 0, minor: 1, patch: 0)!)
            == .failed(.unexpectedResponse))
    }

    @Test("a body of exactly the limit is delivered in full")
    func bodyAtTheLimitIsComplete() async throws {
        let json = #"{"tag_name":"v1.0.0"}"#
        let padding = String(repeating: " ", count: ReleaseFeed.maximumResponseBytes - json.utf8.count)
        let body = Data((json + padding).utf8)
        StubURLProtocol.install { _ in StubReply(status: 200, body: body) }
        let response = try await makeTransport().fetchLatestRelease()
        #expect(response.body == body)
        #expect(UpdateCheck.outcome(for: response, currentVersion: ReleaseVersion(major: 0, minor: 1, patch: 0)!)
            != .failed(.unexpectedResponse))
    }
}
