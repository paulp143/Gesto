#if os(Linux)
import Foundation
import FoundationNetworking
import GestoCore
import Synchronization
import Testing
@testable import GestoLinuxUpdate

@Suite("LinuxReleaseFeedTransport")
struct LinuxReleaseFeedTransportTests {
    /// Collects what the delegate reports; a class because `Mutex` cannot be copied into a closure.
    private final class ResultLog: Sendable {
        private let results = Mutex<[Result<ReleaseFeedResponse, any Error>]>([])
        func add(_ result: Result<ReleaseFeedResponse, any Error>) { results.withLock { $0.append(result) } }
        var all: [Result<ReleaseFeedResponse, any Error>] { results.withLock { $0 } }
    }

    /// Delegate methods get a session and a task that are never started.
    private struct Harness {
        let session = URLSession(configuration: .ephemeral)
        let task: URLSessionDataTask
        let delegate: CappedResponseDelegate
        private let log = ResultLog()

        init(limit: Int) {
            task = session.dataTask(with: URL(string: "https://example.invalid/")!)
            let log = log
            delegate = CappedResponseDelegate(limit: limit) { log.add($0) }
        }

        var results: [Result<ReleaseFeedResponse, any Error>] { log.all }

        func receive(status: Int, headers: [String: String] = [:]) -> URLSession.ResponseDisposition? {
            let response = HTTPURLResponse(
                url: URL(string: "https://example.invalid/")!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers
            )!
            let answer = Mutex<URLSession.ResponseDisposition?>(nil)
            delegate.urlSession(session, dataTask: task, didReceive: response) { disposition in
                answer.withLock { $0 = disposition }
            }
            return answer.withLock { $0 }
        }
    }

    @Test func requestHeadersAndTimeouts() {
        let request = LinuxReleaseFeedTransport.makeRequest(userAgent: "Gesto/1.2.3")
        #expect(request.url == GitHubUpdateEndpoints.latestReleaseURL)
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
        #expect(request.value(forHTTPHeaderField: "X-GitHub-Api-Version") == "2022-11-28")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Gesto/1.2.3")
        #expect(request.httpShouldHandleCookies == false)
        #expect(request.timeoutInterval == 15)

        let configuration = LinuxReleaseFeedTransport.makeSessionConfiguration()
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.httpShouldSetCookies == false)
        #expect(configuration.timeoutIntervalForRequest == 15)
        #expect(configuration.timeoutIntervalForResource == 30)
    }

    @Test func theCheckRefusesEveryRedirect() {
        let harness = Harness(limit: 10)
        let redirect = HTTPURLResponse(
            url: URL(string: "https://example.invalid/")!, statusCode: 302, httpVersion: "HTTP/1.1",
            headerFields: ["Location": "https://elsewhere.invalid/"]
        )!
        let followed = Mutex<URLRequest?>(URLRequest(url: URL(string: "https://elsewhere.invalid/")!))
        harness.delegate.urlSession(
            harness.session, task: harness.task, willPerformHTTPRedirection: redirect,
            newRequest: URLRequest(url: URL(string: "https://elsewhere.invalid/")!)
        ) { request in followed.withLock { $0 = request } }
        #expect(followed.withLock { $0 } == nil)
    }

    @Test func aSmallBodyIsDeliveredWhole() {
        let harness = Harness(limit: 10)
        #expect(harness.receive(status: 200, headers: ["Content-Length": "5"]) == .allow)
        harness.delegate.urlSession(harness.session, dataTask: harness.task, didReceive: Data("hello".utf8))
        harness.delegate.urlSession(harness.session, task: harness.task, didCompleteWithError: nil)
        #expect(harness.results.count == 1)
        let response = try? harness.results.first?.get()
        #expect(response?.statusCode == 200)
        #expect(response?.body == Data("hello".utf8))
    }

    @Test func theBodyStopsAtTheCap() {
        let harness = Harness(limit: 4)
        #expect(harness.receive(status: 200) == .allow)
        harness.delegate.urlSession(harness.session, dataTask: harness.task, didReceive: Data("abcdefgh".utf8))
        // The delegate cancelled the task; the cancellation is not a failure.
        harness.delegate.urlSession(harness.session, task: harness.task, didCompleteWithError: URLError(.cancelled))
        let response = try? harness.results.first?.get()
        #expect(response?.statusCode == 200)
        #expect((response?.body.count ?? 0) > 4)
        // More data after the end changes nothing, and the result is reported once.
        harness.delegate.urlSession(harness.session, dataTask: harness.task, didReceive: Data("ijkl".utf8))
        harness.delegate.urlSession(harness.session, task: harness.task, didCompleteWithError: URLError(.cancelled))
        #expect(harness.results.count == 1)
    }

    @Test func anAnnouncedOversizeBodyIsNeverRead() {
        let harness = Harness(limit: 4)
        #expect(harness.receive(status: 200, headers: ["Content-Length": "5"]) == .cancel)
        harness.delegate.urlSession(harness.session, task: harness.task, didCompleteWithError: URLError(.cancelled))
        let response = try? harness.results.first?.get()
        #expect(response?.statusCode == 200)
        #expect(response?.body.isEmpty == true)
    }

    @Test func aNon200KeepsStatusAndRateLimitHeaders() {
        let harness = Harness(limit: 10)
        #expect(harness.receive(status: 403, headers: ["x-ratelimit-remaining": " 0 ", "Retry-After": "60"]) == .cancel)
        harness.delegate.urlSession(harness.session, task: harness.task, didCompleteWithError: URLError(.cancelled))
        let response = try? harness.results.first?.get()
        #expect(response?.statusCode == 403)
        #expect(response?.rateLimitRemaining == 0)
        #expect(response?.hasRetryAfter == true)
        #expect(response?.body.isEmpty == true)
    }

    @Test func cancellationEndsTheTask() {
        let harness = Harness(limit: 10)
        harness.delegate.urlSession(harness.session, task: harness.task, didCompleteWithError: URLError(.cancelled))
        #expect(harness.results.count == 1)
        if case .failure(let error) = harness.results[0] {
            #expect(error is CancellationError)
        } else {
            Issue.record("cancellation must fail the request")
        }
    }

    @Test func aNetworkErrorIsPassedOn() {
        let harness = Harness(limit: 10)
        harness.delegate.urlSession(harness.session, task: harness.task, didCompleteWithError: URLError(.notConnectedToInternet))
        if case .failure(let error) = harness.results[0] {
            #expect((error as? URLError)?.code == .notConnectedToInternet)
        } else {
            Issue.record("a network error must fail the request")
        }
    }
}
#endif
