#if os(Linux)
import Foundation
import FoundationNetworking
import GestoCore
import Synchronization
import Testing
@testable import GestoLinuxUpdate

@Suite("LinuxReleaseAssetDownloader")
struct LinuxReleaseAssetDownloaderTests {
    private let apiURL = URL(string: "https://api.github.com/repos/paulp143/Gesto/releases/assets/7")!
    private let storageURL = URL(string: "https://release-assets.githubusercontent.com/some/path")!

    private final class Reports: Sendable {
        private let values = Mutex<[UpdateDownloadProgress]>([])
        func add(_ value: UpdateDownloadProgress) { values.withLock { $0.append(value) } }
        var all: [UpdateDownloadProgress] { values.withLock { $0 } }
    }

    private func makeDestination() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("gesto-download-\(UUID().uuidString)")
    }

    private func response(_ url: URL, status: Int = 200, length: Int? = nil) -> HTTPURLResponse {
        var headers: [String: String] = [:]
        if let length { headers["Content-Length"] = String(length) }
        return HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
    }

    /// Runs the delegate through a download as the session would: answer, chunks, end. Returns what the caller sees.
    private func run(
        size: Int,
        limit: Int? = nil,
        answer: HTTPURLResponse,
        chunks: [Int],
        endError: (any Error)? = nil,
        destination: URL,
        reports: Reports = Reports()
    ) async -> (result: Result<Void, any Error>, disposition: URLSession.ResponseDisposition?) {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: apiURL)
        let delegate = LinuxAssetDownloadDelegate(
            destination: destination, expectedSize: size, limit: limit ?? size, progress: { reports.add($0) }
        )
        let disposition = Mutex<URLSession.ResponseDisposition?>(nil)
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                delegate.attach(continuation)
                delegate.urlSession(session, dataTask: task, didReceive: answer) { value in disposition.withLock { $0 = value } }
                if disposition.withLock({ $0 }) == .allow {
                    for count in chunks {
                        delegate.urlSession(session, dataTask: task, didReceive: Data(repeating: 1, count: count))
                    }
                }
                delegate.urlSession(session, task: task, didCompleteWithError: endError)
            }
            return (.success(()), disposition.withLock { $0 })
        } catch {
            return (.failure(error), disposition.withLock { $0 })
        }
    }

    private func failure(_ result: Result<Void, any Error>) -> UpdateInstallFailure? {
        if case .failure(let error) = result { return error as? UpdateInstallFailure }
        return nil
    }

    @Test("request: GET with the binary media type, no cookies, the asset id in the path, and the long timeouts")
    func requestAndConfiguration() throws {
        let request = try #require(LinuxReleaseAssetDownloader.makeRequest(assetID: 7, userAgent: "Gesto/1.2.3"))
        #expect(request.url == apiURL)
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/octet-stream")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Gesto/1.2.3")
        #expect(request.httpShouldHandleCookies == false)
        #expect(LinuxReleaseAssetDownloader.makeRequest(assetID: 0, userAgent: "x") == nil)
        let configuration = LinuxReleaseAssetDownloader.makeSessionConfiguration()
        #expect(configuration.timeoutIntervalForRequest == 30)
        #expect(configuration.timeoutIntervalForResource == 600)
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
    }

    @Test("only one redirect to an allowed host is followed")
    func theDownloadFollowsOnlyAnAllowedRedirect() {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: apiURL)
        func followed(to target: String, delegate: LinuxAssetDownloadDelegate) -> Bool {
            let answer = Mutex<URLRequest?>(nil)
            delegate.urlSession(
                session, task: task, willPerformHTTPRedirection: response(apiURL, status: 302),
                newRequest: URLRequest(url: URL(string: target)!)
            ) { request in answer.withLock { $0 = request } }
            return answer.withLock { $0 } != nil
        }
        let delegate = LinuxAssetDownloadDelegate(destination: makeDestination(), expectedSize: 1, limit: 1, progress: { _ in })
        #expect(followed(to: "http://release-assets.githubusercontent.com/x", delegate: delegate) == false)
        #expect(followed(to: "https://evil.example/x", delegate: delegate) == false)
        #expect(followed(to: "https://release-assets.githubusercontent.com.evil.example/x", delegate: delegate) == false)
        #expect(followed(to: "https://release-assets.githubusercontent.com/x", delegate: delegate))
        #expect(followed(to: "https://objects.githubusercontent.com/x", delegate: delegate) == false, "a second redirect is refused")
    }

    @Test("a wrong status, host or length is an unexpected response and writes no file")
    func aWrongStatusHostOrLengthIsUnexpectedResponse() async {
        let cases: [HTTPURLResponse] = [
            response(storageURL, status: 404), response(storageURL, status: 302),
            response(URL(string: "https://evil.example/x")!), response(storageURL, length: 999),
        ]
        for answer in cases {
            let destination = makeDestination()
            let outcome = await run(size: 10, answer: answer, chunks: [10], destination: destination)
            #expect(failure(outcome.result) == .unexpectedResponse)
            #expect(outcome.disposition == .cancel)
            #expect(!FileManager.default.fileExists(atPath: destination.path))
        }
    }

    @Test("a complete body is written to a file that only the owner can read")
    func aCompleteBodyIsWritten() async throws {
        let destination = makeDestination()
        defer { try? FileManager.default.removeItem(at: destination) }
        let outcome = await run(size: 10, answer: response(storageURL, length: 10), chunks: [4, 6], destination: destination)
        guard case .success = outcome.result else { Issue.record("expected success"); return }
        #expect(try Data(contentsOf: destination).count == 10)
        let attributes = try FileManager.default.attributesOfItem(atPath: destination.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    }

    @Test("more bytes than announced is tooLarge and the file is removed")
    func moreBytesThanAnnouncedIsTooLarge() async {
        let destination = makeDestination()
        let outcome = await run(size: 10, answer: response(storageURL), chunks: [6, 6], destination: destination)
        #expect(failure(outcome.result) == .tooLarge)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("fewer bytes than announced is an unexpected response")
    func fewerBytesIsUnexpected() async {
        let destination = makeDestination()
        let outcome = await run(size: 10, answer: response(storageURL), chunks: [4], destination: destination)
        #expect(failure(outcome.result) == .unexpectedResponse)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("what the end of a task means")
    func outcomeMapping() {
        typealias Delegate = LinuxAssetDownloadDelegate
        func map(_ failure: UpdateInstallFailure? = nil, _ error: (any Error)? = nil, received: Int = 5, size: Int = 5) -> Result<Void, any Error> {
            Delegate.outcome(failure: failure, error: error, received: received, expectedSize: size)
        }
        #expect(failure(map(.tooLarge, URLError(.cancelled))) == .tooLarge)
        if case .failure(let error) = map(nil, URLError(.cancelled)) { #expect(error is CancellationError) } else { Issue.record("expected failure") }
        #expect(failure(map(nil, URLError(.timedOut))) == .network)
        #expect(failure(map(received: 4)) == .unexpectedResponse)
        if case .success = map() {} else { Issue.record("expected success") }
    }

    @Test("a cancelled task removes the file and reports a cancellation")
    func cancelRemovesTheDestination() async {
        let destination = makeDestination()
        let outcome = await run(
            size: 10, answer: response(storageURL), chunks: [3], endError: URLError(.cancelled), destination: destination
        )
        if case .failure(let error) = outcome.result { #expect(error is CancellationError) } else { Issue.record("expected failure") }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("progress is reported at most once per percent and at the end")
    func progressAtMostOnePerPercent() async {
        let destination = makeDestination()
        defer { try? FileManager.default.removeItem(at: destination) }
        let reports = Reports()
        // 1000 bytes in chunks of 1 byte for the first 50 (5 percent steps of 10 bytes) is slow to read; use 10 byte chunks.
        let outcome = await run(size: 1000, answer: response(storageURL), chunks: Array(repeating: 5, count: 200), destination: destination, reports: reports)
        guard case .success = outcome.result else { Issue.record("expected success"); return }
        #expect(reports.all.count <= 101)
        #expect(reports.all.last?.receivedBytes == 1000)
        #expect(zip(reports.all, reports.all.dropFirst()).allSatisfy { $0.receivedBytes < $1.receivedBytes })
    }
}
#endif
