#if os(Linux)
import Foundation
import FoundationNetworking
import GestoCore
import Synchronization

/// libcurl transport (through FoundationNetworking) for the opt-in update check (issue #207). It makes one
/// GET request to GitHub's "latest release" endpoint, the same as the macOS transport: an ephemeral session
/// per check, no cache, no cookies, no credentials, no redirects, a body capped at 1 MiB. Nothing is logged:
/// neither the URL nor the response.
public struct LinuxReleaseFeedTransport: ReleaseFeedTransport {
    static let requestTimeoutSeconds: TimeInterval = 15
    static let resourceTimeoutSeconds: TimeInterval = 30

    private let request: URLRequest
    private let makeConfiguration: @Sendable () -> URLSessionConfiguration

    /// `appVersion` is the version of the running install; the User-Agent "Gesto/<version>" (or "Gesto" without
    /// one) is the only identifier sent. Tests pass a configuration with a stub protocol.
    public init(
        appVersion: String?,
        makeConfiguration: @escaping @Sendable () -> URLSessionConfiguration = LinuxReleaseFeedTransport.makeSessionConfiguration
    ) {
        request = Self.makeRequest(userAgent: GitHubUpdateEndpoints.userAgent(appVersion: appVersion))
        self.makeConfiguration = makeConfiguration
    }

    public func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        let box = TaskBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let delegate = CappedResponseDelegate(limit: ReleaseFeed.maximumResponseBytes) { result in
                    continuation.resume(with: result)
                }
                let session = URLSession(configuration: makeConfiguration(), delegate: delegate, delegateQueue: nil)
                let task = session.dataTask(with: request)
                // The session is released with its task; a cancel that came first ends the task right away.
                session.finishTasksAndInvalidate()
                box.set(task)
                task.resume()
            }
        } onCancel: {
            box.cancel()
        }
    }

    /// GET with the GitHub JSON media type, no cache and no cookies.
    static func makeRequest(userAgent: String) -> URLRequest {
        var request = URLRequest(
            url: GitHubUpdateEndpoints.latestReleaseURL,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: requestTimeoutSeconds
        )
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        for (name, value) in GitHubUpdateEndpoints.checkHeaders(userAgent: userAgent) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        return request
    }

    /// An ephemeral configuration that stores nothing. (corelibs has no `waitsForConnectivity`; it never waits.)
    public static func makeSessionConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = requestTimeoutSeconds
        configuration.timeoutIntervalForResource = resourceTimeoutSeconds
        return configuration
    }
}

/// Holds the task so the cancellation handler can reach it; a cancel before `set` is applied by `set`.
private final class TaskBox: Sendable {
    private struct State {
        var task: URLSessionTask?
        var isCancelled = false
    }

    private let state = Mutex(State())

    func set(_ task: URLSessionTask) {
        let cancelNow = state.withLock { state -> Bool in
            state.task = task
            return state.isCancelled
        }
        if cancelNow { task.cancel() }
    }

    func cancel() {
        let task = state.withLock { state -> URLSessionTask? in
            state.isCancelled = true
            return state.task
        }
        task?.cancel()
    }
}

/// Refuses every redirect, so the request goes to api.github.com only (the 3xx answer then reads as an
/// unexpected response). Reads the body only for a 200 answer that does not announce more than `limit`
/// bytes, and stops after `limit + 1` bytes; `ReleaseFeed.parse` rejects what it gets because it is over the
/// limit, so a longer body never sits in memory. `onFinish` runs exactly once.
final class CappedResponseDelegate: NSObject, URLSessionDataDelegate, Sendable {
    private struct State {
        var statusCode: Int?
        var rateLimitRemaining: Int?
        var hasRetryAfter = false
        var body = Data()
        var isCollecting = false
        /// The delegate itself ended the task (no body wanted, or the cap was reached).
        var stoppedOnPurpose = false
        var isFinished = false
    }

    private let limit: Int
    private let onFinish: @Sendable (Result<ReleaseFeedResponse, any Error>) -> Void
    private let state = Mutex(State())

    init(limit: Int, onFinish: @escaping @Sendable (Result<ReleaseFeedResponse, any Error>) -> Void) {
        self.limit = limit
        self.onFinish = onFinish
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        guard let http = response as? HTTPURLResponse else {
            completionHandler(.cancel)
            return
        }
        let remaining = http.value(forHTTPHeaderField: "x-ratelimit-remaining").flatMap {
            Int($0.trimmingCharacters(in: .whitespaces))
        }
        let wantsBody = http.statusCode == 200 && http.expectedContentLength <= Int64(limit)
        state.withLock { state in
            state.statusCode = http.statusCode
            state.rateLimitRemaining = remaining
            state.hasRetryAfter = http.value(forHTTPHeaderField: "retry-after") != nil
            state.isCollecting = wantsBody
            state.stoppedOnPurpose = !wantsBody
        }
        // The outcome of every other answer does not depend on its body: stop reading it.
        completionHandler(wantsBody ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let reachedCap = state.withLock { state -> Bool in
            guard state.isCollecting, !state.isFinished else { return false }
            state.body.append(data)
            guard state.body.count > limit else { return false }
            state.isCollecting = false
            state.stoppedOnPurpose = true
            return true
        }
        if reachedCap { dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let result = state.withLock { state -> Result<ReleaseFeedResponse, any Error>? in
            guard !state.isFinished else { return nil }
            state.isFinished = true
            if let error {
                let isCancellation = (error as? URLError)?.code == .cancelled
                if isCancellation, state.stoppedOnPurpose, let status = state.statusCode {
                    return .success(response(status: status, state: state))
                }
                return .failure(isCancellation ? CancellationError() : error)
            }
            guard let status = state.statusCode else { return .failure(URLError(.badServerResponse)) }
            return .success(response(status: status, state: state))
        }
        if let result { onFinish(result) }
    }

    private func response(status: Int, state: borrowing State) -> ReleaseFeedResponse {
        ReleaseFeedResponse(
            statusCode: status,
            body: state.body,
            rateLimitRemaining: state.rateLimitRemaining,
            hasRetryAfter: state.hasRetryAfter
        )
    }
}
#endif
