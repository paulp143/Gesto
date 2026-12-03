#if os(Linux)
import Foundation
import FoundationNetworking
import GestoCore
import Synchronization

/// Downloads one asset of a release (issue #207): the archive or its signature. It runs only when the user asks to
/// install an update. One ephemeral session per download: no cache, no cookies, no credentials. It makes one GET
/// request to GitHub's asset API and follows exactly one redirect, over HTTPS, to GitHub's asset storage (the same
/// rules as the macOS downloader, kept in `GitHubUpdateEndpoints`). Nothing is logged: neither the URL nor the response.
public struct LinuxReleaseAssetDownloader: UpdateDownloader {
    static let requestTimeoutSeconds: TimeInterval = 30
    /// The whole download, from the first byte of the request to the last of the body.
    static let resourceTimeoutSeconds: TimeInterval = 600

    private let userAgent: String
    private let makeConfiguration: @Sendable () -> URLSessionConfiguration

    /// `appVersion` is the version of the running install. Tests pass a configuration with a stub protocol.
    public init(
        appVersion: String?,
        makeConfiguration: @escaping @Sendable () -> URLSessionConfiguration = LinuxReleaseAssetDownloader.makeSessionConfiguration
    ) {
        userAgent = GitHubUpdateEndpoints.userAgent(appVersion: appVersion)
        self.makeConfiguration = makeConfiguration
    }

    /// The configuration of the update check with the longer timeouts of a download.
    public static func makeSessionConfiguration() -> URLSessionConfiguration {
        let configuration = LinuxReleaseFeedTransport.makeSessionConfiguration()
        configuration.timeoutIntervalForRequest = requestTimeoutSeconds
        configuration.timeoutIntervalForResource = resourceTimeoutSeconds
        return configuration
    }

    /// GET for the binary: no cache and no cookies; nil for an asset id of 0 or less.
    static func makeRequest(assetID: Int, userAgent: String) -> URLRequest? {
        guard let url = GitHubUpdateEndpoints.assetURL(id: assetID) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: requestTimeoutSeconds)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        for (field, value) in GitHubUpdateEndpoints.downloadHeaders(userAgent: userAgent) {
            request.setValue(value, forHTTPHeaderField: field)
        }
        return request
    }

    /// Writes exactly `asset.size` bytes to `destination`, which is removed again on any failure. Throws
    /// `UpdateInstallFailure` or `CancellationError`.
    public func download(
        _ asset: ReleaseAsset,
        to destination: URL,
        progress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) async throws {
        guard let request = Self.makeRequest(assetID: asset.id, userAgent: userAgent) else {
            throw UpdateInstallFailure.unexpectedResponse
        }
        try Task.checkCancellation()
        let delegate = LinuxAssetDownloadDelegate(
            destination: destination,
            expectedSize: asset.size,
            limit: min(asset.size, ReleaseFeed.maximumLinuxArchiveBytes),
            progress: progress
        )
        let session = URLSession(configuration: makeConfiguration(), delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.dataTask(with: request)
        let box = DownloadTaskBox()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.attach(continuation)
                box.set(task)
                task.resume()
            }
        } onCancel: {
            box.cancel()
        }
    }
}

/// Holds the task so the cancellation handler can reach it; a cancel before `set` is applied by `set`.
private final class DownloadTaskBox: Sendable {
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

/// Session delegate of one download (issue #207). It receives the body in the chunks the session delivers and writes
/// them straight to the file. It lets exactly one allowed redirect through and checks the answer before the first
/// byte is written. All mutable state sits in one lock.
final class LinuxAssetDownloadDelegate: NSObject, URLSessionDataDelegate, Sendable {
    private struct State {
        var redirects = 0
        var handle: FileHandle?
        var received = 0
        var lastReported = 0
        /// Why the delegate cancelled the task itself. It wins over the cancellation error that follows.
        var failure: UpdateInstallFailure?
        var continuation: CheckedContinuation<Void, any Error>?
    }

    private let destination: URL
    private let expectedSize: Int
    private let limit: Int
    private let progress: @Sendable (UpdateDownloadProgress) -> Void
    private let state = Mutex(State())

    /// `limit` is the most bytes that may arrive; more is `.tooLarge`.
    init(destination: URL, expectedSize: Int, limit: Int, progress: @escaping @Sendable (UpdateDownloadProgress) -> Void) {
        self.destination = destination
        self.expectedSize = expectedSize
        self.limit = limit
        self.progress = progress
    }

    /// Hands over the continuation that the end of the task resumes. Call it before the task is resumed.
    func attach(_ continuation: CheckedContinuation<Void, any Error>) {
        state.withLock { $0.continuation = continuation }
    }

    /// Follows the first redirect that `GitHubUpdateEndpoints.isAllowedRedirect` accepts, without cookies, and
    /// refuses every other. A refused redirect comes back as the answer, which `didReceive response` rejects.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        let allowed = state.withLock { state -> Bool in
            guard GitHubUpdateEndpoints.isAllowedRedirect(from: response.url, to: request.url, redirectsSoFar: state.redirects) else {
                return false
            }
            state.redirects += 1
            return true
        }
        guard allowed else {
            completionHandler(nil)
            return
        }
        var next = request
        next.httpShouldHandleCookies = false
        completionHandler(next)
    }

    /// Accepts only a 200 from `api.github.com` or an allowed storage host whose announced length, if any, equals
    /// the announced size; then opens the file (mode 0600). Anything else cancels the task.
    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        guard let http = response as? HTTPURLResponse,
              GitHubUpdateEndpoints.isAcceptedAssetResponse(
                  statusCode: http.statusCode,
                  host: http.url?.host,
                  expectedContentLength: http.expectedContentLength,
                  expectedSize: expectedSize
              )
        else {
            reject(.unexpectedResponse, completionHandler)
            return
        }
        guard FileManager.default.createFile(atPath: destination.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              let handle = try? FileHandle(forWritingTo: destination)
        else {
            reject(.storageFailed, completionHandler)
            return
        }
        state.withLock { $0.handle = handle }
        completionHandler(.allow)
    }

    private func reject(_ failure: UpdateInstallFailure, _ completionHandler: @Sendable (URLSession.ResponseDisposition) -> Void) {
        state.withLock { $0.failure = $0.failure ?? failure }
        completionHandler(.cancel)
    }

    /// Counts and writes a chunk. More than `limit` bytes is `.tooLarge`; a write error (a full disk) is
    /// `.storageFailed`. Both cancel the task. Progress goes out when the whole percent changes.
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let handle = state.withLock { state -> FileHandle? in
            guard state.failure == nil, let handle = state.handle else { return nil }
            state.received += data.count
            if state.received > limit {
                state.failure = .tooLarge
                return nil
            }
            return handle
        }
        guard let handle else {
            dataTask.cancel()
            return
        }
        do {
            try handle.write(contentsOf: data)
        } catch {
            state.withLock { $0.failure = $0.failure ?? .storageFailed }
            dataTask.cancel()
            return
        }
        let report = state.withLock { state -> Int? in
            guard GitHubUpdateEndpoints.shouldReport(received: state.received, previous: state.lastReported, total: expectedSize) else {
                return nil
            }
            state.lastReported = state.received
            return state.received
        }
        if let report {
            progress(UpdateDownloadProgress(receivedBytes: report, totalBytes: expectedSize))
        }
    }

    /// The end of the task: closes the file, removes it again on failure and resumes the caller.
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let (continuation, result) = state.withLock { state -> (CheckedContinuation<Void, any Error>?, Result<Void, any Error>) in
            try? state.handle?.close()
            state.handle = nil
            let result = Self.outcome(failure: state.failure, error: error, received: state.received, expectedSize: expectedSize)
            let continuation = state.continuation
            state.continuation = nil
            return (continuation, result)
        }
        if case .failure = result {
            try? FileManager.default.removeItem(at: destination)
        }
        continuation?.resume(with: result)
    }

    /// What the end of a task means: the failure the delegate stored wins; then cancellation (the caller's, so
    /// `CancellationError`); then any other error (`.network`); then a body of the wrong size.
    static func outcome(
        failure: UpdateInstallFailure?,
        error: (any Error)?,
        received: Int,
        expectedSize: Int
    ) -> Result<Void, any Error> {
        if let failure { return .failure(failure) }
        if let error {
            if (error as? URLError)?.code == .cancelled { return .failure(CancellationError()) }
            return .failure(UpdateInstallFailure.network)
        }
        guard received == expectedSize else { return .failure(UpdateInstallFailure.unexpectedResponse) }
        return .success(())
    }
}
#endif
