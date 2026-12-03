import Foundation
import GestoCore
import os

/// Answers immediately and counts how often it was asked. Tests never touch the network.
actor FakeReleaseFeedTransport: ReleaseFeedTransport {
    private(set) var fetchCount = 0
    private let result: Result<ReleaseFeedResponse, any Error>

    init(result: Result<ReleaseFeedResponse, any Error>) {
        self.result = result
    }

    func fetchLatestRelease() async throws -> ReleaseFeedResponse {
        fetchCount += 1
        return try result.get()
    }
}

/// Collects the URLs a model asked to open.
@MainActor
final class OpenedURLs {
    private(set) var urls: [URL] = []

    func record(_ url: URL) {
        urls.append(url)
    }
}

/// A 200 answer whose newest release is `tag`.
func releaseResponse(tag: String) -> ReleaseFeedResponse {
    let json = #"{"tag_name":"\#(tag)"}"#
    return ReleaseFeedResponse(statusCode: 200, body: Data(json.utf8), rateLimitRemaining: nil)
}

// MARK: Update install (issue #196)

/// Downloads nothing: it ends at once, with `failure` if given. Counts its calls.
final class ImmediateUpdateDownloader: UpdateDownloader, Sendable {
    private let calls = OSAllocatedUnfairLock(initialState: 0)
    private let failure: UpdateInstallFailure?

    init(failure: UpdateInstallFailure? = nil) {
        self.failure = failure
    }

    var callCount: Int { calls.withLock { $0 } }

    func download(
        _ asset: ReleaseAsset,
        to destination: URL,
        progress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) async throws {
        calls.withLock { $0 += 1 }
        if let failure { throw failure }
    }
}

/// Accepts every archive and returns an app of the expected version, or throws `failure`.
final class ImmediateUpdateVerifier: UpdateVerifier, Sendable {
    private let failure: UpdateInstallFailure?

    init(failure: UpdateInstallFailure? = nil) {
        self.failure = failure
    }

    func verify(
        _ download: DownloadedUpdate,
        in workDirectory: URL,
        expectedVersion: ReleaseVersion,
        currentVersion: ReleaseVersion
    ) async throws -> VerifiedUpdate {
        if let failure { throw failure }
        return VerifiedUpdate(
            appURL: workDirectory.appendingPathComponent("extracted").appendingPathComponent("Gesto.app"),
            version: expectedVersion
        )
    }
}

/// Makes real work directories below a private root (created on first use) and records what the install did.
final class RecordingUpdateInstaller: UpdateInstaller, Sendable {
    private struct State {
        var blockerCalls = 0
        var installs: [VerifiedUpdate] = []
        var discarded: [URL] = []
    }

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-install-model-tests-\(UUID().uuidString)")
    private let blockerValue: UpdateInstallBlocker?
    private let installFailure: UpdateInstallFailure?
    private let state = OSAllocatedUnfairLock(initialState: State())

    init(blocker: UpdateInstallBlocker? = nil, installFailure: UpdateInstallFailure? = nil) {
        self.blockerValue = blocker
        self.installFailure = installFailure
    }

    var blockerCalls: Int { state.withLock { $0.blockerCalls } }
    var installs: [VerifiedUpdate] { state.withLock { $0.installs } }
    var discarded: [URL] { state.withLock { $0.discarded } }

    func blocker() -> UpdateInstallBlocker? {
        state.withLock { $0.blockerCalls += 1 }
        return blockerValue
    }

    func makeWorkDirectory() throws -> URL {
        let directory = root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func install(_ update: VerifiedUpdate, workDirectory: URL) async throws {
        state.withLock { $0.installs.append(update) }
        if let installFailure { throw installFailure }
    }

    func discard(workDirectory: URL) {
        state.withLock { $0.discarded.append(workDirectory) }
        try? FileManager.default.removeItem(at: workDirectory)
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: root)
    }
}

/// Answers the confirmation dialog and records which versions it was asked about.
@MainActor
final class RecordedConfirmations {
    private(set) var asked: [ReleaseVersion] = []
    private let answer: Bool

    init(answer: Bool) {
        self.answer = answer
    }

    func ask(_ version: ReleaseVersion) -> Bool {
        asked.append(version)
        return answer
    }
}

@MainActor
final class TerminationCounter {
    private(set) var count = 0

    func record() {
        count += 1
    }
}

/// An install model on top of fakes, with the fakes kept so a test can look at them.
@MainActor
struct InstallRig {
    let model: UpdateInstallModel
    let downloader: ImmediateUpdateDownloader
    let installer: RecordingUpdateInstaller
    let confirmations: RecordedConfirmations
    let opened: OpenedURLs
    let terminations: TerminationCounter
}

/// The running version is 0.2.0 unless given. `confirm` is the answer of the dialog.
@MainActor
func makeTestInstallRig(
    blocker: UpdateInstallBlocker? = nil,
    confirm: Bool = true,
    downloadFailure: UpdateInstallFailure? = nil,
    verifyFailure: UpdateInstallFailure? = nil,
    installFailure: UpdateInstallFailure? = nil,
    currentVersion: ReleaseVersion? = ReleaseVersion(major: 0, minor: 2, patch: 0),
    enabled: Bool = true
) -> InstallRig {
    let downloader = ImmediateUpdateDownloader(failure: downloadFailure)
    let installer = RecordingUpdateInstaller(blocker: blocker, installFailure: installFailure)
    let confirmations = RecordedConfirmations(answer: confirm)
    let opened = OpenedURLs()
    let terminations = TerminationCounter()
    let controller = UpdateInstallController(
        currentVersion: currentVersion,
        downloader: downloader,
        verifier: ImmediateUpdateVerifier(failure: verifyFailure),
        installer: installer,
        isEnabled: { enabled },
        terminateApp: { terminations.record() }
    )
    let model = UpdateInstallModel(
        controller: controller,
        confirmRestart: { confirmations.ask($0) },
        openURL: { opened.record($0) }
    )
    return InstallRig(
        model: model, downloader: downloader, installer: installer,
        confirmations: confirmations, opened: opened, terminations: terminations
    )
}

@MainActor
func makeTestInstallModel(blocker: UpdateInstallBlocker? = nil, confirm: Bool = true, downloadFailure: UpdateInstallFailure? = nil) -> UpdateInstallModel {
    makeTestInstallRig(blocker: blocker, confirm: confirm, downloadFailure: downloadFailure).model
}

/// A download that never ends by itself: it waits until the test cancels it or calls `finish()`. For the views that
/// show a running install.
actor SuspendingUpdateDownloader: UpdateDownloader {
    private(set) var started = 0
    private var continuation: CheckedContinuation<Void, any Error>?

    func download(
        _ asset: ReleaseAsset,
        to destination: URL,
        progress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) async throws {
        started += 1
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation = $0 }
        } onCancel: {
            Task { await self.cancelWaiting() }
        }
    }

    private func cancelWaiting() {
        continuation?.resume(throwing: CancellationError())
        continuation = nil
    }

    func finish() {
        continuation?.resume()
        continuation = nil
    }
}

/// An install model whose download does not end, with the pieces a test needs to start and stop it.
@MainActor
struct BusyInstallRig {
    let model: UpdateInstallModel
    let downloader: SuspendingUpdateDownloader
    let installer: RecordingUpdateInstaller
}

@MainActor
func makeBusyInstallRig() -> BusyInstallRig {
    let downloader = SuspendingUpdateDownloader()
    let installer = RecordingUpdateInstaller()
    let controller = UpdateInstallController(
        currentVersion: ReleaseVersion(major: 0, minor: 2, patch: 0),
        downloader: downloader,
        verifier: ImmediateUpdateVerifier(),
        installer: installer,
        isEnabled: { true },
        terminateApp: {}
    )
    let model = UpdateInstallModel(controller: controller, confirmRestart: { _ in false }, openURL: { _ in })
    return BusyInstallRig(model: model, downloader: downloader, installer: installer)
}

/// A 200 answer whose newest release is `tag` and has the install archive `Gesto-<version>.zip`.
func releaseResponseWithArchive(tag: String) -> ReleaseFeedResponse {
    let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    let json = #"{"tag_name":"\#(tag)","assets":[{"id":13,"name":"Gesto-\#(version).zip","size":2500000,"state":"uploaded"}]}"#
    return ReleaseFeedResponse(statusCode: 200, body: Data(json.utf8), rateLimitRemaining: nil)
}
