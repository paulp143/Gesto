import Foundation
import GestoCore
import os
import Testing

/// What the stub answers for a request.
private struct AssetStubReply: Sendable {
    var status = 200
    var headers: [String: String] = [:]
    /// The body, delivered chunk by chunk.
    var chunks: [Data] = []
    /// If set, the request fails with this error instead of getting an answer (offline, timeout).
    var failure: URLError.Code?
    /// After the chunks the request neither finishes nor fails, so a test can cancel it mid-download.
    var hangs = false
}

/// Stands in for the network below a real `URLSession`: it records the requests that reach it and answers
/// with the reply of the installed handler. A 3xx reply with a `Location` header is offered to the session as
/// a redirect first, like a real HTTP stack does. If the session refuses it, the 3xx reply is delivered as the
/// final answer. If it follows, the new request reaches the stub as a request of its own.
private final class AssetStubURLProtocol: URLProtocol {
    private struct State {
        var handler: (@Sendable (URLRequest) -> AssetStubReply)?
        var requests: [URLRequest] = []
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    static func install(_ handler: @escaping @Sendable (URLRequest) -> AssetStubReply) {
        state.withLock { $0 = State(handler: handler) }
    }

    static var requests: [URLRequest] {
        state.withLock { $0.requests }
    }

    static func configuration() -> URLSessionConfiguration {
        let configuration = GitHubReleaseAssetDownloader.makeSessionConfiguration()
        configuration.protocolClasses = [AssetStubURLProtocol.self]
        return configuration
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let request = self.request
        let reply = Self.state.withLock { state -> AssetStubReply in
            state.requests.append(request)
            return state.handler?(request) ?? AssetStubReply(status: 500)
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
        for chunk in reply.chunks {
            client?.urlProtocol(self, didLoad: chunk)
        }
        if !reply.hangs {
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

/// The downloader through a real `URLSession` on top of `AssetStubURLProtocol`. Serialized because the stub's
/// state is shared.
@Suite("GitHub release asset downloader through a real session", .serialized)
struct GitHubReleaseAssetDownloaderSessionTests {
    private let api = "https://api.github.com/repos/paulp143/Gesto/releases/assets/13"
    private let storage = "https://release-assets.githubusercontent.com/some/path"

    /// A private folder per test, removed by the test.
    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-asset-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func makeDownloader() -> GitHubReleaseAssetDownloader {
        GitHubReleaseAssetDownloader(appVersion: "1.2.3") { AssetStubURLProtocol.configuration() }
    }

    private func body(_ size: Int) -> Data {
        Data((0..<size).map { UInt8($0 % 251) })
    }

    /// Runs one download and returns the failure it ended with (nil on success).
    private func failure(
        of asset: ReleaseAsset, to destination: URL, progress: @escaping @Sendable (UpdateDownloadProgress) -> Void = { _ in }
    ) async -> (any Error)? {
        do {
            try await makeDownloader().download(asset, to: destination, progress: progress)
            return nil
        } catch {
            return error
        }
    }

    private func isFailure(_ error: (any Error)?, _ expected: UpdateInstallFailure) -> Bool {
        (error as? UpdateInstallFailure) == expected
    }

    /// The handler of a normal download: api.github.com answers with a redirect, the storage host with the body.
    private func installRedirectToStorage(body data: Data, contentLength: Int? = nil, hangs: Bool = false) {
        let storage = self.storage
        AssetStubURLProtocol.install { request in
            if request.url?.host == "api.github.com" {
                return AssetStubReply(status: 302, headers: ["Location": storage])
            }
            var headers = ["Content-Type": "application/octet-stream"]
            headers["Content-Length"] = String(contentLength ?? data.count)
            let half = data.count / 2
            return AssetStubReply(
                status: 200, headers: headers, chunks: [data.prefix(half), data.suffix(data.count - half)], hangs: hangs
            )
        }
    }

    @Test("one allowed redirect is followed and exactly the announced bytes are written")
    func downloadsThroughOneRedirect() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let data = body(300_000)
        installRedirectToStorage(body: data)
        let destination = folder.appendingPathComponent("Gesto-1.2.3.zip")
        let reports = OSAllocatedUnfairLock<[Int]>(initialState: [])
        let error = await failure(of: ReleaseAsset(id: 13, size: data.count), to: destination) { progress in
            reports.withLock { $0.append(progress.receivedBytes) }
        }
        #expect(error == nil)
        #expect(try Data(contentsOf: destination) == data)
        let requests = AssetStubURLProtocol.requests
        #expect(requests.map { $0.url?.host } == ["api.github.com", "release-assets.githubusercontent.com"])
        #expect(requests.first?.value(forHTTPHeaderField: "Accept") == "application/octet-stream")
        #expect(requests.first?.value(forHTTPHeaderField: "User-Agent") == "Gesto/1.2.3")
        let seen = reports.withLock { $0 }
        #expect(!seen.isEmpty)
        #expect(seen == seen.sorted())
        #expect(seen.last == data.count)
        // Nothing marks the file as downloaded from the internet, so Gatekeeper does not ask about it.
        #expect(getxattr(destination.path, "com.apple.quarantine", nil, 0, 0, 0) == -1)
        // The file is private to the user.
        let permissions = try FileManager.default.attributesOfItem(atPath: destination.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
    }

    @Test("a redirect to a foreign host is refused: one request, no file")
    func foreignRedirectIsRefused() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        AssetStubURLProtocol.install { _ in
            AssetStubReply(status: 302, headers: ["Location": "https://evil.example/x"])
        }
        let destination = folder.appendingPathComponent("a.zip")
        let error = await failure(of: ReleaseAsset(id: 13, size: 10), to: destination)
        #expect(isFailure(error, .unexpectedResponse))
        #expect(AssetStubURLProtocol.requests.count == 1)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("a second redirect is refused")
    func secondRedirectIsRefused() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let storage = self.storage
        AssetStubURLProtocol.install { request in
            if request.url?.host == "api.github.com" {
                return AssetStubReply(status: 302, headers: ["Location": storage])
            }
            return AssetStubReply(status: 302, headers: ["Location": "https://objects.githubusercontent.com/y"])
        }
        let destination = folder.appendingPathComponent("a.zip")
        let error = await failure(of: ReleaseAsset(id: 13, size: 10), to: destination)
        #expect(isFailure(error, .unexpectedResponse))
        #expect(AssetStubURLProtocol.requests.count == 2)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("a status other than 200 is an unexpected response")
    func notFound() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        AssetStubURLProtocol.install { _ in AssetStubReply(status: 404) }
        let destination = folder.appendingPathComponent("a.zip")
        let error = await failure(of: ReleaseAsset(id: 13, size: 10), to: destination)
        #expect(isFailure(error, .unexpectedResponse))
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("a body longer than announced is too large and the file is removed")
    func bodyTooLong() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        // No Content-Length, so only the running count can notice.
        let storage = self.storage
        let data = body(1000)
        AssetStubURLProtocol.install { request in
            request.url?.host == "api.github.com"
                ? AssetStubReply(status: 302, headers: ["Location": storage])
                : AssetStubReply(status: 200, chunks: [data])
        }
        let destination = folder.appendingPathComponent("a.zip")
        let error = await failure(of: ReleaseAsset(id: 13, size: 900), to: destination)
        #expect(isFailure(error, .tooLarge))
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("a Content-Length that differs from the announced size is an unexpected response")
    func contentLengthMismatch() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        installRedirectToStorage(body: body(1000), contentLength: 1000)
        let destination = folder.appendingPathComponent("a.zip")
        let error = await failure(of: ReleaseAsset(id: 13, size: 999), to: destination)
        #expect(isFailure(error, .unexpectedResponse))
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("a body shorter than announced is an unexpected response and the file is removed")
    func bodyTooShort() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let storage = self.storage
        let data = body(500)
        AssetStubURLProtocol.install { request in
            request.url?.host == "api.github.com"
                ? AssetStubReply(status: 302, headers: ["Location": storage])
                : AssetStubReply(status: 200, chunks: [data])
        }
        let destination = folder.appendingPathComponent("a.zip")
        let error = await failure(of: ReleaseAsset(id: 13, size: 900), to: destination)
        #expect(isFailure(error, .unexpectedResponse))
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("a network error is a network failure")
    func offline() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        AssetStubURLProtocol.install { _ in AssetStubReply(failure: .notConnectedToInternet) }
        let destination = folder.appendingPathComponent("a.zip")
        let error = await failure(of: ReleaseAsset(id: 13, size: 10), to: destination)
        #expect(isFailure(error, .network))
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("a cancelled task ends with CancellationError and leaves no file")
    func cancelled() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let data = body(1000)
        installRedirectToStorage(body: data, contentLength: 5000, hangs: true)
        let destination = folder.appendingPathComponent("a.zip")
        let downloader = makeDownloader()
        let task = Task {
            try await downloader.download(ReleaseAsset(id: 13, size: 5000), to: destination) { _ in }
        }
        // Wait until the body has started to arrive: the file exists then.
        for _ in 0..<500 where !FileManager.default.fileExists(atPath: destination.path) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(FileManager.default.fileExists(atPath: destination.path))
        task.cancel()
        let result = await task.result
        if case .failure(let error) = result {
            #expect(error is CancellationError)
        } else {
            Issue.record("a cancelled download must not succeed")
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("a file that cannot be written is an install failure")
    func writeFailure() async throws {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("gesto-asset-tests-\(UUID().uuidString)")
            .appendingPathComponent("no-such-folder")
            .appendingPathComponent("a.zip")
        installRedirectToStorage(body: body(1000))
        let error = await failure(of: ReleaseAsset(id: 13, size: 1000), to: missing)
        #expect(isFailure(error, .installFailed))
    }

    @Test("an asset id that makes no URL is an unexpected response")
    func invalidAssetID() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        AssetStubURLProtocol.install { _ in AssetStubReply(status: 200) }
        let error = await failure(of: ReleaseAsset(id: 0, size: 10), to: folder.appendingPathComponent("a.zip"))
        #expect(isFailure(error, .unexpectedResponse))
        #expect(AssetStubURLProtocol.requests.isEmpty)
    }
}
