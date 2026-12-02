import Foundation
import GestoCore
import os
import Testing

/// The parts of the update download that need no network: the request, the session configuration, the
/// redirect rule and how the end of a task becomes a result (issue #193).
@Suite("GitHub release asset downloader")
struct GitHubReleaseAssetDownloaderTests {
    private func url(_ string: String) -> URL? { URL(string: string) }

    // MARK: redirect rule

    @Test("the two GitHub storage hosts are allowed, once, over HTTPS, from api.github.com")
    func allowedRedirects() {
        let api = url("https://api.github.com/repos/paulp143/Gesto/releases/assets/13")
        for host in ["release-assets.githubusercontent.com", "objects.githubusercontent.com"] {
            let target = url("https://\(host)/path?x=1")
            #expect(GitHubReleaseAssetDownloader.isAllowedRedirect(from: api, to: target, redirectsSoFar: 0), "\(host)")
        }
        // The comparison ignores the case of the host.
        #expect(GitHubReleaseAssetDownloader.isAllowedRedirect(
            from: url("https://API.GitHub.com/x"), to: url("https://Release-Assets.GitHubUserContent.com/x"), redirectsSoFar: 0
        ))
    }

    @Test("every other redirect is refused")
    func refusedRedirects() {
        let api = url("https://api.github.com/repos/paulp143/Gesto/releases/assets/13")
        let good = url("https://release-assets.githubusercontent.com/x")
        let refused: [(from: URL?, to: URL?, so: Int, why: String)] = [
            (api, url("http://release-assets.githubusercontent.com/x"), 0, "plain http"),
            (api, url("https://evil.example/x"), 0, "foreign host"),
            (api, url("https://objects.githubusercontent.com.evil.example/x"), 0, "host with an allowed prefix"),
            (api, url("https://evil-objects.githubusercontent.com/x"), 0, "another subdomain"),
            (api, url("https://githubusercontent.com/x"), 0, "the bare domain"),
            (api, url("https://release-assets.githubusercontent.com:8443/x"), 0, "another port"),
            (api, url("https://user:pass@release-assets.githubusercontent.com/x"), 0, "user info"),
            (api, good, 1, "a second redirect"),
            (url("https://github.com/x"), good, 0, "a source other than api.github.com"),
            (nil, good, 0, "no source"),
            (api, nil, 0, "no target"),
        ]
        for case_ in refused {
            #expect(
                !GitHubReleaseAssetDownloader.isAllowedRedirect(from: case_.from, to: case_.to, redirectsSoFar: case_.so),
                "refused: \(case_.why)"
            )
        }
        // Port 443 spelled out is the default port and fine.
        #expect(GitHubReleaseAssetDownloader.isAllowedRedirect(
            from: api, to: url("https://release-assets.githubusercontent.com:443/x"), redirectsSoFar: 0
        ))
    }

    // MARK: request and configuration

    @Test("the asset URL is built from the id")
    func assetURL() {
        #expect(GitHubReleaseAssetDownloader.assetURL(id: 42)?.absoluteString
            == "https://api.github.com/repos/paulp143/Gesto/releases/assets/42")
        #expect(GitHubReleaseAssetDownloader.assetURL(id: 0) == nil)
        #expect(GitHubReleaseAssetDownloader.assetURL(id: -1) == nil)
    }

    @Test("the request asks for the binary and carries only the User-Agent as identifier")
    func request() throws {
        let request = try #require(GitHubReleaseAssetDownloader.makeRequest(assetID: 42, userAgent: "Gesto/1.2.3"))
        #expect(request.url?.path == "/repos/paulp143/Gesto/releases/assets/42")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/octet-stream")
        #expect(request.value(forHTTPHeaderField: "X-GitHub-Api-Version") == "2022-11-28")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Gesto/1.2.3")
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.httpShouldHandleCookies == false)
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
        #expect(GitHubReleaseAssetDownloader.makeRequest(assetID: 0, userAgent: "Gesto") == nil)
    }

    @Test("the User-Agent is shared with the update check")
    func userAgent() {
        #expect(GitHubReleaseFeedTransport.userAgent(appVersion: "1.2.3") == "Gesto/1.2.3")
        #expect(GitHubReleaseFeedTransport.userAgent(appVersion: nil) == "Gesto")
        #expect(GitHubReleaseAssetDownloader(appVersion: "1.2.3").userAgent == "Gesto/1.2.3")
        #expect(GitHubReleaseAssetDownloader(appVersion: nil).userAgent == "Gesto")
    }

    @Test("the session stores nothing and waits at most five minutes")
    func configuration() {
        let configuration = GitHubReleaseAssetDownloader.makeSessionConfiguration()
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.httpShouldSetCookies == false)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.waitsForConnectivity == false)
        #expect(configuration.timeoutIntervalForRequest == 30)
        #expect(configuration.timeoutIntervalForResource == 300)
    }

    // MARK: progress

    @Test("progress is reported when the whole percent changes, and at the end")
    func shouldReport() {
        #expect(GitHubReleaseAssetDownloader.shouldReport(received: 100, previous: 0, total: 10_000))
        #expect(!GitHubReleaseAssetDownloader.shouldReport(received: 150, previous: 100, total: 10_000))
        #expect(GitHubReleaseAssetDownloader.shouldReport(received: 200, previous: 100, total: 10_000))
        #expect(GitHubReleaseAssetDownloader.shouldReport(received: 10_000, previous: 9_990, total: 10_000))
        // A total of 0 or less must not divide by zero.
        #expect(GitHubReleaseAssetDownloader.shouldReport(received: 5, previous: 0, total: 0))
    }

    // MARK: end of a task

    @Test("the end of a task: a stored failure wins, then cancellation, then other errors, then a short body")
    func outcomeTable() {
        func result(_ failure: UpdateInstallFailure?, _ error: (any Error)?, _ received: Int, _ size: Int = 100)
            -> Result<Void, any Error> {
            AssetDownloadDelegate.outcome(failure: failure, error: error, received: received, expectedSize: size)
        }
        func failure(of result: Result<Void, any Error>) -> UpdateInstallFailure? {
            if case .failure(let error) = result { return error as? UpdateInstallFailure }
            return nil
        }
        func isCancellation(_ result: Result<Void, any Error>) -> Bool {
            if case .failure(let error) = result { return error is CancellationError }
            return false
        }
        #expect(failure(of: result(.tooLarge, URLError(.cancelled), 101)) == .tooLarge)
        #expect(isCancellation(result(nil, URLError(.cancelled), 10)))
        #expect(failure(of: result(nil, URLError(.timedOut), 10)) == .network)
        #expect(failure(of: result(nil, URLError(.notConnectedToInternet), 0)) == .network)
        #expect(failure(of: result(nil, nil, 99)) == .unexpectedResponse)
        #expect(failure(of: result(nil, nil, 101)) == .unexpectedResponse)
        if case .success = result(nil, nil, 100) {} else { Issue.record("exact size must succeed") }
    }

    // MARK: redirect delegate

    private func redirect(
        _ delegate: AssetDownloadDelegate, from source: String, to target: String
    ) throws -> URLRequest? {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let sourceURL = try #require(URL(string: source))
        let task = session.dataTask(with: sourceURL)
        let response = try #require(HTTPURLResponse(
            url: sourceURL, statusCode: 302, httpVersion: "HTTP/1.1",
            headerFields: ["Location": target]
        ))
        var next = URLRequest(url: try #require(URL(string: target)))
        next.httpShouldHandleCookies = true
        let answer = OSAllocatedUnfairLock<URLRequest??>(initialState: .none)
        delegate.urlSession(session, task: task, willPerformHTTPRedirection: response, newRequest: next) { request in
            answer.withLock { $0 = .some(request) }
        }
        return try #require(answer.withLock { $0 })
    }

    @Test("the delegate follows one allowed redirect without cookies and refuses everything else")
    func delegateRedirects() throws {
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let delegate = AssetDownloadDelegate(destination: destination, expectedSize: 10, limit: 10) { _ in }
        let api = "https://api.github.com/repos/paulp143/Gesto/releases/assets/13"

        // A foreign host is refused and does not use up the one allowed redirect.
        #expect(try redirect(delegate, from: api, to: "https://evil.example/x") == nil)

        let followed = try #require(try redirect(delegate, from: api, to: "https://release-assets.githubusercontent.com/x"))
        #expect(followed.url?.host == "release-assets.githubusercontent.com")
        #expect(followed.httpShouldHandleCookies == false)

        // A second redirect, even to an allowed host, is refused.
        #expect(try redirect(delegate, from: "https://release-assets.githubusercontent.com/x",
                             to: "https://objects.githubusercontent.com/y") == nil)
    }

    // MARK: the final answer

    /// Calls the delegate with a 200 answer from `url` and returns what it decided.
    private func answer(
        _ delegate: AssetDownloadDelegate, from url: String, headers: [String: String]
    ) throws -> URLSession.ResponseDisposition? {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let responseURL = try #require(URL(string: url))
        let task = session.dataTask(with: responseURL)
        let response = try #require(HTTPURLResponse(url: responseURL, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers))
        let decision = OSAllocatedUnfairLock<URLSession.ResponseDisposition?>(initialState: nil)
        delegate.urlSession(session, dataTask: task, didReceive: response) { disposition in
            decision.withLock { $0 = disposition }
        }
        return decision.withLock { $0 }
    }

    @Test("a 200 from a host that is neither the API nor GitHub's storage is refused before anything is written")
    func finalAnswerFromForeignHost() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-asset-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let destination = folder.appendingPathComponent("a.zip")
        let delegate = AssetDownloadDelegate(destination: destination, expectedSize: 10, limit: 10) { _ in }
        #expect(try answer(delegate, from: "https://evil.example/x", headers: ["Content-Length": "10"]) == .cancel)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("a 200 straight from the API or without Content-Length is accepted")
    func finalAnswerAccepted() throws {
        for (url, headers) in [
            ("https://api.github.com/repos/paulp143/Gesto/releases/assets/13", ["Content-Length": "10"]),
            ("https://release-assets.githubusercontent.com/x", [String: String]()),
        ] {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-asset-tests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let destination = folder.appendingPathComponent("a.zip")
            let delegate = AssetDownloadDelegate(destination: destination, expectedSize: 10, limit: 10) { _ in }
            #expect(try answer(delegate, from: url, headers: headers) == .allow, "\(url)")
            #expect(FileManager.default.fileExists(atPath: destination.path))
        }
    }
}
