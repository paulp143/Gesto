import Foundation
import GestoCore
import os

/// Downloads the update archive of a release (issue #193). It runs only when the user asks to install an
/// update. One ephemeral session per download: no cache, no cookies, no credentials. It makes one GET request to
/// GitHub's asset API and follows exactly one redirect, over HTTPS, to GitHub's asset storage. Nothing is
/// logged: neither the URL nor the response.
struct GitHubReleaseAssetDownloader: UpdateDownloader {
    static let apiHost = "api.github.com"
    /// Where GitHub's asset API redirects to. `release-assets.githubusercontent.com` is what it uses today;
    /// `objects.githubusercontent.com` is what it used before. Compared exactly, never by prefix or suffix.
    static let allowedRedirectHosts: Set<String> = ["release-assets.githubusercontent.com", "objects.githubusercontent.com"]
    static let requestTimeoutSeconds: TimeInterval = 30
    /// The whole download, from the first byte of the request to the last of the body.
    static let resourceTimeoutSeconds: TimeInterval = 300

    let userAgent: String
    private let makeConfiguration: @Sendable () -> URLSessionConfiguration

    /// `appVersion` comes from `AppVersion.shortVersion(in:)`. `makeConfiguration` is the seam for tests, which
    /// add a stub protocol.
    init(
        appVersion: String?,
        makeConfiguration: @escaping @Sendable () -> URLSessionConfiguration = GitHubReleaseAssetDownloader.makeSessionConfiguration
    ) {
        self.userAgent = GitHubReleaseFeedTransport.userAgent(appVersion: appVersion)
        self.makeConfiguration = makeConfiguration
    }

    /// `https://api.github.com/repos/<owner>/<name>/releases/assets/<id>`; nil for an id of 0 or less.
    static func assetURL(id: Int) -> URL? {
        guard id > 0 else { return nil }
        return URL(string: "https://\(apiHost)/repos/\(ReleaseFeed.repositorySlug)/releases/assets/\(id)")
    }

    /// GET for the binary, with the same headers as the update check otherwise: no cache and no cookies.
    static func makeRequest(assetID: Int, userAgent: String) -> URLRequest? {
        guard let url = assetURL(id: assetID) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: requestTimeoutSeconds)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        return request
    }

    /// The configuration of the update check (nothing stored, no waiting for connectivity) with the longer
    /// timeouts of a download.
    static func makeSessionConfiguration() -> URLSessionConfiguration {
        let configuration = GitHubReleaseFeedTransport.makeSessionConfiguration()
        configuration.timeoutIntervalForRequest = requestTimeoutSeconds
        configuration.timeoutIntervalForResource = resourceTimeoutSeconds
        return configuration
    }

    /// The only redirect that is followed: the first one, from `api.github.com` to HTTPS on an allowed host,
    /// on the default port and without user info. Hosts are compared case-insensitively and exactly.
    static func isAllowedRedirect(from source: URL?, to target: URL?, redirectsSoFar: Int) -> Bool {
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

    /// True when the whole percent changed since the last report, or at the end: at most 101 reports.
    static func shouldReport(received: Int, previous: Int, total: Int) -> Bool {
        if received == total { return true }
        let divisor = max(total, 1)
        return received * 100 / divisor != previous * 100 / divisor
    }

    /// Writes exactly `asset.size` bytes to `destination`, which is removed again on any failure. Throws
    /// `UpdateInstallFailure` or `CancellationError`.
    func download(
        _ asset: ReleaseAsset,
        to destination: URL,
        progress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) async throws {
        guard let request = Self.makeRequest(assetID: asset.id, userAgent: userAgent) else {
            throw UpdateInstallFailure.unexpectedResponse
        }
        try Task.checkCancellation()
        let delegate = AssetDownloadDelegate(
            destination: destination,
            expectedSize: asset.size,
            limit: min(asset.size, ReleaseFeed.maximumInstallArchiveBytes),
            progress: progress
        )
        // The session holds its delegate until it is invalidated, which happens when the task has ended.
        let session = URLSession(configuration: makeConfiguration(), delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.dataTask(with: request)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.attach(continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }
}

/// Session delegate of one download (issue #193). It receives the body in the chunks URLSession delivers and
/// writes them straight to the file, so there is no per-byte work. It lets exactly one allowed redirect through
/// and checks the answer before the first byte is written. All mutable state sits in one lock; URLSession calls
/// the delegate on its own serial queue.
final class AssetDownloadDelegate: NSObject, URLSessionDataDelegate, Sendable {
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
    private let state = OSAllocatedUnfairLock(initialState: State())

    /// `limit` is the most bytes that may arrive; more is `.tooLarge`.
    init(
        destination: URL,
        expectedSize: Int,
        limit: Int,
        progress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) {
        self.destination = destination
        self.expectedSize = expectedSize
        self.limit = limit
        self.progress = progress
    }

    /// Hands over the continuation that the end of the task resumes. Call it before the task is resumed.
    func attach(_ continuation: CheckedContinuation<Void, any Error>) {
        state.withLock { $0.continuation = continuation }
    }

    /// Follows the first redirect that `isAllowedRedirect` accepts, without cookies, and refuses every other.
    /// A refused redirect comes back as the answer, which `didReceive response` then rejects.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        let allowed = state.withLock { state -> Bool in
            guard GitHubReleaseAssetDownloader.isAllowedRedirect(
                from: response.url, to: request.url, redirectsSoFar: state.redirects
            ) else { return false }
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

    /// Accepts only a 200 from `api.github.com` or an allowed storage host whose announced length, if any,
    /// equals the announced size; then opens the file (mode 0600). Anything else cancels the task.
    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let host = http.url?.host?.lowercased(),
              host == GitHubReleaseAssetDownloader.apiHost || GitHubReleaseAssetDownloader.allowedRedirectHosts.contains(host),
              http.expectedContentLength < 0 || http.expectedContentLength == Int64(expectedSize)
        else {
            reject(.unexpectedResponse, completionHandler)
            return
        }
        guard FileManager.default.createFile(atPath: destination.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              let handle = try? FileHandle(forWritingTo: destination)
        else {
            reject(.installFailed, completionHandler)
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
    /// `.installFailed`. Both cancel the task. Progress goes out when the whole percent changes.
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
            state.withLock { $0.failure = $0.failure ?? .installFailed }
            dataTask.cancel()
            return
        }
        let report = state.withLock { state -> Int? in
            guard GitHubReleaseAssetDownloader.shouldReport(
                received: state.received, previous: state.lastReported, total: expectedSize
            ) else { return nil }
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
            let result = Self.outcome(
                failure: state.failure, error: error, received: state.received, expectedSize: expectedSize
            )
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
