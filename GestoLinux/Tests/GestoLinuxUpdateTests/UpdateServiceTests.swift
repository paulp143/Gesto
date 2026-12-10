#if os(Linux)
import Foundation
import GestoAgentProtocol
import GestoCore
import Synchronization
import Testing
@testable import GestoLinuxUpdate

/// Answers 404 at once, or never (until the request is cancelled). Counts the calls and the cancellations.
private final class StubTransport: ReleaseFeedTransport, Sendable {
    private let calls = Mutex(0)
    private let cancellations = Mutex(0)
    private let hangs: Bool

    init(hangs: Bool = false) { self.hangs = hangs }

    var callCount: Int { calls.withLock { $0 } }
    var cancellationCount: Int { cancellations.withLock { $0 } }

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        calls.withLock { $0 += 1 }
        if hangs {
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                cancellations.withLock { $0 += 1 }
                throw error
            }
        }
        return ReleaseFeedResponse(statusCode: 404, body: Data(), rateLimitRemaining: nil)
    }
}

/// Answers with a release `0.2.0`, with or without the Linux package.
private final class ReleaseTransport: ReleaseFeedTransport, Sendable {
    private let calls = Mutex(0)
    private let withLinuxPackage: Bool

    init(withLinuxPackage: Bool = true) { self.withLinuxPackage = withLinuxPackage }

    var callCount: Int { calls.withLock { $0 } }

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        calls.withLock { $0 += 1 }
        func asset(_ id: Int, _ name: String, _ size: Int) -> String {
            """
            {"url": "https://api.github.com/repos/paulp143/Gesto/releases/assets/\(id)", "id": \(id), "name": "\(name)",
             "state": "uploaded", "size": \(size)}
            """
        }
        let assets = withLinuxPackage
            ? [asset(21, "gesto-0.2.0-linux-amd64.tar.gz", 9_000), asset(22, "gesto-0.2.0-linux-amd64.tar.gz.sig", 500)]
            : [asset(15, "gesto_0.2.0_amd64.deb", 9_000)]
        let body = """
        {"html_url": "https://github.com/paulp143/Gesto/releases/tag/v0.2.0", "tag_name": "v0.2.0", "draft": false,
         "prerelease": false, "assets": [\(assets.joined(separator: ","))]}
        """
        return ReleaseFeedResponse(statusCode: 200, body: Data(body.utf8), rateLimitRemaining: nil)
    }
}

/// Writes nothing; records the asset ids in order. With `hangs` a call waits until it is cancelled.
private final class FakeDownloader: UpdateDownloader, Sendable {
    private let ids = Mutex<[Int]>([])
    private let cancellations = Mutex(0)
    private let hangs: Bool

    init(hangs: Bool = false) { self.hangs = hangs }

    var assetIDs: [Int] { ids.withLock { $0 } }
    var cancellationCount: Int { cancellations.withLock { $0 } }

    func download(_ asset: ReleaseAsset, to destination: URL, progress: @escaping @Sendable (UpdateDownloadProgress) -> Void) async throws {
        ids.withLock { $0.append(asset.id) }
        if hangs {
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                cancellations.withLock { $0 += 1 }
                throw error
            }
        }
    }
}

private final class FakeVerifier: UpdateVerifier, Sendable {
    private let downloads = Mutex<[DownloadedUpdate]>([])
    var seen: [DownloadedUpdate] { downloads.withLock { $0 } }

    func verify(_ download: DownloadedUpdate, in workDirectory: URL, expectedVersion: ReleaseVersion, currentVersion: ReleaseVersion) async throws -> VerifiedUpdate {
        downloads.withLock { $0.append(download) }
        return VerifiedUpdate(appURL: workDirectory.appendingPathComponent("unpacked/gesto-\(expectedVersion)"), version: expectedVersion)
    }
}

private final class FakeInstaller: UpdateInstaller, Sendable {
    private let blockerValue: UpdateInstallBlocker?
    private let installs = Mutex(0)
    private let discards = Mutex<[URL]>([])
    private let made = Mutex<[URL]>([])

    init(blocker: UpdateInstallBlocker? = nil) { blockerValue = blocker }

    var installCount: Int { installs.withLock { $0 } }
    var discarded: [URL] { discards.withLock { $0 } }
    var workDirectories: [URL] { made.withLock { $0 } }

    func blocker() -> UpdateInstallBlocker? { blockerValue }

    func makeWorkDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-service-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        made.withLock { $0.append(url) }
        return url
    }

    func install(_ update: VerifiedUpdate, workDirectory: URL) async throws { installs.withLock { $0 += 1 } }

    func discard(workDirectory: URL) {
        discards.withLock { $0.append(workDirectory) }
        try? FileManager.default.removeItem(at: workDirectory)
    }
}

@MainActor
/// Answers like `ReleaseTransport`, but the first check is slow: an install asked for during it has to wait.
private final class SlowFirstCheckTransport: ReleaseFeedTransport, Sendable {
    private let calls = Mutex(0)
    let inner: ReleaseTransport

    init(inner: ReleaseTransport) { self.inner = inner }

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        let isFirst = calls.withLock { count -> Bool in
            count += 1
            return count == 1
        }
        if isFirst { try await Task.sleep(for: .milliseconds(300)) }
        return try await inner.fetchLatestRelease()
    }
}

private final class Recorder {
    var statuses: [UpdateStatusMessage] = []
    var rests = 0
}

@MainActor
@Suite("UpdateService")
struct UpdateServiceTests {
    private let version = ReleaseVersion(major: 0, minor: 1, patch: 0)

    private func makeService(
        transport: any ReleaseFeedTransport,
        blocker: UpdateInstallBlocker? = nil,
        isDebianPackage: Bool = false,
        downloader: FakeDownloader = FakeDownloader(),
        verifier: FakeVerifier = FakeVerifier(),
        installer: FakeInstaller? = nil,
        requestRestart: @escaping @MainActor () -> Void = {}
    ) -> (UpdateService, Recorder) {
        let service = UpdateService(
            currentVersion: version, transport: transport, downloader: downloader, verifier: verifier,
            installer: installer ?? FakeInstaller(blocker: blocker),
            isDebianPackage: isDebianPackage, requestRestart: requestRestart
        )
        let recorder = Recorder()
        service.onStatus = { recorder.statuses.append($0) }
        service.onRest = { recorder.rests += 1 }
        return (service, recorder)
    }

    private func wait(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<500 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func settingOffMeansNoTransportCall() async {
        let transport = StubTransport()
        let (service, recorder) = makeService(transport: transport)
        service.handle(.checkNow)
        service.handle(.checkAtLaunch)
        await wait { recorder.rests >= 2 }
        #expect(transport.callCount == 0)
        #expect(recorder.statuses.isEmpty)
        #expect(recorder.rests >= 2)
    }

    @Test func switchingOffCancelsARunningCheck() async {
        let transport = StubTransport(hangs: true)
        let (service, recorder) = makeService(transport: transport)
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { service.status.check == .checking }
        #expect(service.status.check == .checking)
        #expect(recorder.rests == 0)
        service.handle(.setEnabled(false))
        await wait { transport.cancellationCount == 1 }
        #expect(transport.cancellationCount == 1)
        #expect(service.status.check == .idle)
        // The rest follows the cancellation on another task, so wait for it instead of checking at once.
        await wait { recorder.rests > 0 }
        #expect(recorder.rests > 0)
    }

    @Test func inputEndCancelsAndRests() async {
        let transport = StubTransport(hangs: true)
        let (service, recorder) = makeService(transport: transport)
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { service.status.check == .checking }
        service.inputEnded()
        await wait { transport.cancellationCount == 1 }
        #expect(transport.cancellationCount == 1)
        #expect(recorder.rests > 0)
    }

    @Test func restsAfterACheckFinishes() async {
        let transport = StubTransport()
        let (service, recorder) = makeService(transport: transport)
        service.handle(.setEnabled(true))
        service.handle(.checkAtLaunch)
        await wait { recorder.rests > 0 }
        #expect(transport.callCount == 1)
        #expect(service.status.check == .noPublishedRelease)
        #expect(recorder.rests > 0)
    }

    @Test func statusFollowsEveryStateChange() async {
        let transport = StubTransport()
        let (service, recorder) = makeService(transport: transport)
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { recorder.statuses.count >= 2 }
        #expect(recorder.statuses.map(\.check) == [.checking, .noPublishedRelease])
        #expect(recorder.statuses.allSatisfy { $0.install == .idle })
    }

    @Test func aDebianInstallReportsSystemManagedAndDebian() async {
        let transport = StubTransport()
        let (service, recorder) = makeService(transport: transport, blocker: .systemManaged, isDebianPackage: true)
        #expect(service.status.blocker == .systemManaged)
        #expect(service.status.isDebianPackage)
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { recorder.statuses.count >= 2 }
        #expect(recorder.statuses.allSatisfy { $0.blocker == .systemManaged && $0.isDebianPackage })
    }

    @Test func installRunsAFreshCheckThenPrepares() async {
        let transport = ReleaseTransport()
        let downloader = FakeDownloader()
        let verifier = FakeVerifier()
        let installer = FakeInstaller()
        defer { installer.workDirectories.forEach { try? FileManager.default.removeItem(at: $0) } }
        let (service, _) = makeService(transport: transport, downloader: downloader, verifier: verifier, installer: installer)
        service.handle(.setEnabled(true))
        service.handle(.install)
        await wait { service.status.install == .awaitingConfirmation(version: "0.2.0") }
        #expect(service.status.install == .awaitingConfirmation(version: "0.2.0"))
        #expect(transport.callCount == 1, "the install started with a fresh check")
        #expect(downloader.assetIDs == [22, 21], "the signature first, then the archive")
        let download = verifier.seen.first
        #expect(download?.archive.lastPathComponent == "gesto-0.2.0-linux-amd64.tar.gz")
        #expect(download?.signature?.lastPathComponent == "gesto-0.2.0-linux-amd64.tar.gz.sig")
        #expect(installer.installCount == 0, "nothing is installed before the user confirms")
        #expect(service.status.check == .available(version: "0.2.0", installable: true))
    }

    @Test func aBlockerMeansNoDownload() async {
        let transport = ReleaseTransport()
        let downloader = FakeDownloader()
        let (service, recorder) = makeService(transport: transport, blocker: .folderNotWritable, downloader: downloader)
        service.handle(.setEnabled(true))
        service.handle(.install)
        await wait { recorder.rests > 0 }
        #expect(downloader.assetIDs.isEmpty)
        #expect(service.status.install == .idle)
        #expect(service.status.check == .available(version: "0.2.0", installable: false))
    }

    @Test func aReleaseWithoutLinuxPackageMeansNoDownload() async {
        let downloader = FakeDownloader()
        let (service, recorder) = makeService(transport: ReleaseTransport(withLinuxPackage: false), downloader: downloader)
        service.handle(.setEnabled(true))
        service.handle(.install)
        await wait { recorder.rests > 0 }
        #expect(downloader.assetIDs.isEmpty)
        #expect(service.status.install == .idle)
        #expect(service.status.check == .available(version: "0.2.0", installable: false))
    }

    @Test func installWithTheSettingOffDoesNothing() async {
        let transport = ReleaseTransport()
        let downloader = FakeDownloader()
        let (service, recorder) = makeService(transport: transport, downloader: downloader)
        service.handle(.install)
        await wait { recorder.rests > 0 }
        #expect(transport.callCount == 0)
        #expect(downloader.assetIDs.isEmpty)
    }

    @Test func confirmInstallsAndRequestsRestart() async {
        final class Restarts: @unchecked Sendable { var count = 0 }
        let restarts = Restarts()
        let installer = FakeInstaller()
        defer { installer.workDirectories.forEach { try? FileManager.default.removeItem(at: $0) } }
        let (service, _) = makeService(transport: ReleaseTransport(), installer: installer, requestRestart: { restarts.count += 1 })
        service.handle(.setEnabled(true))
        service.handle(.install)
        await wait { service.status.install == .awaitingConfirmation(version: "0.2.0") }
        service.handle(.confirm)
        await wait { restarts.count == 1 }
        #expect(installer.installCount == 1)
        #expect(restarts.count == 1)
    }

    @Test func confirmWithoutAPreparedUpdateDoesNothing() async {
        let installer = FakeInstaller()
        let (service, recorder) = makeService(transport: ReleaseTransport(), installer: installer)
        service.handle(.setEnabled(true))
        service.handle(.confirm)
        await wait { recorder.rests > 0 }
        #expect(installer.installCount == 0)
    }

    @Test func cancelDiscardsAndRests() async {
        let installer = FakeInstaller()
        let (service, recorder) = makeService(transport: ReleaseTransport(), installer: installer)
        service.handle(.setEnabled(true))
        service.handle(.install)
        await wait { service.status.install == .awaitingConfirmation(version: "0.2.0") }
        let restsBefore = recorder.rests
        #expect(restsBefore == 0, "waiting for the confirmation keeps the helper alive")
        service.handle(.cancel)
        #expect(service.status.install == .idle)
        #expect(installer.discarded.contains(installer.workDirectories[0]))
        #expect(!FileManager.default.fileExists(atPath: installer.workDirectories[0].path))
        // The check that switching on started may still be in flight; the service rests once it has finished.
        await wait { recorder.rests > restsBefore }
        #expect(recorder.rests > restsBefore)
    }

    @Test func switchingOffCancelsAnInstall() async {
        let downloader = FakeDownloader(hangs: true)
        let installer = FakeInstaller()
        let (service, recorder) = makeService(transport: ReleaseTransport(), downloader: downloader, installer: installer)
        service.handle(.setEnabled(true))
        service.handle(.install)
        await wait { downloader.assetIDs.count == 1 }
        #expect(service.status.install != .idle)
        #expect(recorder.rests == 0)
        service.handle(.setEnabled(false))
        await wait { downloader.cancellationCount == 1 }
        #expect(downloader.cancellationCount == 1)
        #expect(service.status.install == .idle)
        #expect(installer.discarded.contains(installer.workDirectories[0]))
        // The helper rests as soon as the cancelled preparation has returned.
        await wait { recorder.rests > 0 }
        #expect(recorder.rests > 0)
    }

    @Test func waitingForConfirmationKeepsTheHelperAlive() async {
        let installer = FakeInstaller()
        defer { installer.workDirectories.forEach { try? FileManager.default.removeItem(at: $0) } }
        let (service, recorder) = makeService(transport: ReleaseTransport(), installer: installer)
        service.handle(.setEnabled(true))
        service.handle(.install)
        await wait { service.status.install == .awaitingConfirmation(version: "0.2.0") }
        // A later check changes nothing about the prepared update and does not let the helper rest.
        service.handle(.checkNow)
        try? await Task.sleep(for: .milliseconds(200))
        #expect(recorder.rests == 0)
        #expect(service.status.install == .awaitingConfirmation(version: "0.2.0"))
    }

    @Test func anUnknownCurrentVersionFailsTheCheck() async {
        let transport = StubTransport()
        let service = UpdateService(
            currentVersion: nil, transport: transport, downloader: FakeDownloader(), verifier: FakeVerifier(),
            installer: FakeInstaller(), isDebianPackage: false, requestRestart: {}
        )
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        await wait { service.status.check == .failed(.unknownCurrentVersion) }
        #expect(service.status.check == .failed(.unknownCurrentVersion))
        #expect(transport.callCount == 0)
    }


    @Test("an install asked for during a running check waits for the check, then runs")
    func installDuringACheckWaitsForIt() async {
        let inner = ReleaseTransport()
        let installer = FakeInstaller()
        defer { installer.workDirectories.forEach { try? FileManager.default.removeItem(at: $0) } }
        let (service, _) = makeService(transport: SlowFirstCheckTransport(inner: inner), installer: installer)
        service.handle(.setEnabled(true))
        service.handle(.checkNow)
        service.handle(.install)
        #expect(service.status.install == .idle, "nothing is downloaded while the check runs")
        await wait { service.status.install == .awaitingConfirmation(version: "0.2.0") }
        #expect(service.status.install == .awaitingConfirmation(version: "0.2.0"))
        #expect(inner.callCount == 2, "the check, then the fresh check of the install")
        #expect(installer.installCount == 0)
    }
}
#endif
