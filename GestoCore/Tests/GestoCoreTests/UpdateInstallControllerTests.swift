import Foundation
import Testing
@testable import GestoCore

private struct OtherError: Error {}

/// Downloads nothing. Call `n` (numbered from 1) fails with `failures[n - 1]` if there is one. With `suspends`
/// a call waits until the test calls `finish(call:)`; cancelling it ends it with `CancellationError`, unless
/// `ignoresCancellation` is set, which models a downloader that delivers a result after a cancel.
actor FakeUpdateDownloader: UpdateDownloader {
    private(set) var assets: [ReleaseAsset] = []
    private(set) var destinations: [URL] = []
    /// Cancellation signals received, whether or not the call honored them.
    private(set) var cancelSignals = 0
    private let failures: [(any Error)?]
    private let suspends: Bool
    private let ignoresCancellation: Bool
    private var sinks: [@Sendable (UpdateDownloadProgress) -> Void] = []
    private var continuations: [Int: CheckedContinuation<Void, any Error>] = [:]

    init(failures: [(any Error)?] = [], suspends: Bool = false, ignoresCancellation: Bool = false) {
        self.failures = failures
        self.suspends = suspends
        self.ignoresCancellation = ignoresCancellation
    }

    func download(
        _ asset: ReleaseAsset,
        to destination: URL,
        progress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) async throws {
        assets.append(asset)
        destinations.append(destination)
        sinks.append(progress)
        let call = assets.count
        if suspends {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuations[call] = $0 }
            } onCancel: {
                Task { await self.cancel(call: call) }
            }
        }
        if call <= failures.count, let failure = failures[call - 1] { throw failure }
    }

    private func cancel(call: Int) {
        cancelSignals += 1
        guard !ignoresCancellation, let continuation = continuations.removeValue(forKey: call) else { return }
        continuation.resume(throwing: CancellationError())
    }

    /// Lets a suspended call end normally. Does nothing if it was cancelled or finished.
    func finish(call: Int) {
        continuations.removeValue(forKey: call)?.resume()
    }

    /// Reports progress through the closure that call `call` received.
    func report(call: Int, bytes: Int) {
        sinks[call - 1](UpdateDownloadProgress(receivedBytes: bytes, totalBytes: assets[call - 1].size))
    }
}

/// Accepts every archive and returns an app for the expected version, or throws `failure`.
actor FakeUpdateVerifier: UpdateVerifier {
    struct Call: Equatable {
        let archive: URL
        let signature: URL?
        let workDirectory: URL
        let expectedVersion: ReleaseVersion
        let currentVersion: ReleaseVersion
    }

    private(set) var calls: [Call] = []
    private let failure: (any Error)?
    private let suspends: Bool
    private let ignoresCancellation: Bool
    private var continuations: [Int: CheckedContinuation<Void, any Error>] = [:]

    init(failure: (any Error)? = nil, suspends: Bool = false, ignoresCancellation: Bool = false) {
        self.failure = failure
        self.suspends = suspends
        self.ignoresCancellation = ignoresCancellation
    }

    func verify(
        _ download: DownloadedUpdate,
        in workDirectory: URL,
        expectedVersion: ReleaseVersion,
        currentVersion: ReleaseVersion
    ) async throws -> VerifiedUpdate {
        calls.append(Call(archive: download.archive, signature: download.signature, workDirectory: workDirectory, expectedVersion: expectedVersion, currentVersion: currentVersion))
        let call = calls.count
        if suspends {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuations[call] = $0 }
            } onCancel: {
                Task { await self.cancel(call: call) }
            }
        }
        if let failure { throw failure }
        return VerifiedUpdate(
            appURL: workDirectory.appendingPathComponent("extracted").appendingPathComponent("Gesto.app"),
            version: expectedVersion
        )
    }

    private func cancel(call: Int) {
        guard !ignoresCancellation, let continuation = continuations.removeValue(forKey: call) else { return }
        continuation.resume(throwing: CancellationError())
    }

    /// Lets a suspended call end normally. Does nothing if it was cancelled or finished.
    func finish(call: Int) {
        continuations.removeValue(forKey: call)?.resume()
    }
}

/// Makes real directories below a private root, so tests see on disk what was cleaned up.
actor FakeUpdateInstaller: UpdateInstaller {
    nonisolated let root: URL
    private let blockerValue: UpdateInstallBlocker?
    private let failsToMakeDirectory: Bool
    private let installError: UpdateInstallFailure?
    private let suspendsInstall: Bool
    private var installContinuation: CheckedContinuation<Void, Never>?
    private(set) var installCalls: [VerifiedUpdate] = []

    /// With `suspendsInstall` the install waits until the test calls `finishInstall()`, like a swap that is running.
    init(
        blocker: UpdateInstallBlocker? = nil,
        failsToMakeDirectory: Bool = false,
        installError: UpdateInstallFailure? = nil,
        suspendsInstall: Bool = false
    ) {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-install-tests-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        blockerValue = blocker
        self.failsToMakeDirectory = failsToMakeDirectory
        self.installError = installError
        self.suspendsInstall = suspendsInstall
    }

    nonisolated func blocker() -> UpdateInstallBlocker? { blockerValue }

    nonisolated func makeWorkDirectory() throws -> URL {
        if failsToMakeDirectory { throw CocoaError(.fileWriteUnknown) }
        let directory = root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func install(_ update: VerifiedUpdate, workDirectory: URL) async throws {
        installCalls.append(update)
        if suspendsInstall {
            await withCheckedContinuation { installContinuation = $0 }
        }
        if let installError { throw installError }
    }

    /// Lets a suspended install end (with `installError` if one was given).
    func finishInstall() {
        installContinuation?.resume()
        installContinuation = nil
    }

    nonisolated func discard(workDirectory: URL) {
        try? FileManager.default.removeItem(at: workDirectory)
    }

    /// Names of the work directories that still exist.
    nonisolated func workDirectories() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []).sorted()
    }

    nonisolated func cleanup() {
        try? FileManager.default.removeItem(at: root)
    }
}

@MainActor
private final class StateLog {
    var states: [UpdateInstallState] = []
}

@MainActor
private final class Counter {
    var count = 0
}

@MainActor
private final class Flag {
    var value: Bool
    init(_ value: Bool) { self.value = value }
}

@Suite("UpdateInstallController")
@MainActor
struct UpdateInstallControllerTests {
    private let current = ReleaseVersion(major: 0, minor: 2, patch: 0)!
    private let newer = ReleaseVersion(major: 0, minor: 3, patch: 0)!
    private let archive = ReleaseAsset(id: 13, size: 2_500_000)

    private struct Rig {
        let controller: UpdateInstallController
        let downloader: FakeUpdateDownloader
        let verifier: FakeUpdateVerifier
        let installer: FakeUpdateInstaller
        let terminations: Counter
        let log: StateLog
        let enabled: Flag
    }

    private func makeRig(
        currentVersion: ReleaseVersion?? = nil,
        downloader: FakeUpdateDownloader = FakeUpdateDownloader(),
        verifier: FakeUpdateVerifier = FakeUpdateVerifier(),
        installer: FakeUpdateInstaller = FakeUpdateInstaller(),
        enabled: Bool = true,
        platform: UpdatePlatform = .macOS
    ) -> Rig {
        let terminations = Counter()
        let log = StateLog()
        let flag = Flag(enabled)
        let controller = UpdateInstallController(
            currentVersion: currentVersion ?? current,
            downloader: downloader,
            verifier: verifier,
            installer: installer,
            isEnabled: { flag.value },
            terminateApp: { terminations.count += 1 },
            platform: platform
        )
        controller.onStateChange = { log.states.append($0) }
        return Rig(
            controller: controller, downloader: downloader, verifier: verifier, installer: installer,
            terminations: terminations, log: log, enabled: flag
        )
    }

    private func release(archive: ReleaseAsset? = ReleaseAsset(id: 13, size: 2_500_000)) -> ReleaseInfo {
        let url = URL(string: "https://github.com/paulp143/Gesto/releases/tag/v0.3.0")!
        return ReleaseInfo(version: newer, pageURL: url, installArchive: archive)
    }

    private func linuxRelease() -> ReleaseInfo {
        let url = URL(string: "https://github.com/paulp143/Gesto/releases/tag/v0.3.0")!
        return ReleaseInfo(
            version: newer, pageURL: url,
            linuxArchive: ReleaseAsset(id: 21, size: 9_000_000), linuxSignature: ReleaseAsset(id: 22, size: 500)
        )
    }

    @Test("on Linux the signature is downloaded first and handed to the verifier with the archive")
    func linuxDownloadsSignatureFirst() async {
        let rig = makeRig(platform: .linux)
        defer { rig.installer.cleanup() }
        let reached = await rig.controller.prepare(linuxRelease())
        #expect(reached)
        let assets = await rig.downloader.assets
        #expect(assets.map(\.id) == [22, 21])
        let destinations = await rig.downloader.destinations
        #expect(destinations.map(\.lastPathComponent) == ["gesto-0.3.0-linux-amd64.tar.gz.sig", "gesto-0.3.0-linux-amd64.tar.gz"])
        let calls = await rig.verifier.calls
        #expect(calls.count == 1)
        #expect(calls.first?.archive.lastPathComponent == "gesto-0.3.0-linux-amd64.tar.gz")
        #expect(calls.first?.signature?.lastPathComponent == "gesto-0.3.0-linux-amd64.tar.gz.sig")
    }

    @Test("on Linux a release without a signature is not prepared")
    func linuxNeedsSignature() async {
        let rig = makeRig(platform: .linux)
        defer { rig.installer.cleanup() }
        let url = URL(string: "https://github.com/paulp143/Gesto/releases/tag/v0.3.0")!
        let release = ReleaseInfo(version: newer, pageURL: url, linuxArchive: ReleaseAsset(id: 21, size: 9_000_000))
        #expect(await rig.controller.prepare(release) == false)
        #expect(await rig.downloader.assets.isEmpty)
    }

    @Test("a failing signature download ends the run before the archive is requested")
    func signatureFailureSkipsArchive() async {
        let rig = makeRig(downloader: FakeUpdateDownloader(failures: [UpdateInstallFailure.network]), platform: .linux)
        defer { rig.installer.cleanup() }
        #expect(await rig.controller.prepare(linuxRelease()) == false)
        #expect(await rig.downloader.assets.count == 1)
        #expect(rig.controller.state == .failed(.network))
    }

    @Test("on macOS no signature is downloaded and none reaches the verifier")
    func macOSHasNoSignature() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        _ = await rig.controller.prepare(release())
        #expect(await rig.downloader.assets.count == 1)
        #expect(await rig.verifier.calls.first?.signature == nil)
    }

    /// Waits up to five seconds, by the clock: a count of yields could run out too early on a loaded CI runner.
    private func waitFor(_ what: String, _ condition: () async -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < deadline {
            if await condition() { return }
            await Task.yield()
        }
        Issue.record("timed out waiting for \(what)")
    }

    /// Lets queued main-actor work run, for the checks that something did not happen.
    private func settle() async {
        for _ in 0..<100 { await Task.yield() }
    }

    private func isDownloading(_ state: UpdateInstallState, bytes: Int) -> Bool {
        if case .downloading(let progress) = state { return progress.receivedBytes == bytes }
        return false
    }

    // MARK: prepare

    @Test("a release with an archive is downloaded, verified and waits for confirmation")
    func happyPath() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.log.states == [
            .downloading(UpdateDownloadProgress(receivedBytes: 0, totalBytes: 2_500_000)),
            .verifying,
            .awaitingConfirmation(newer),
        ])
        let directories = rig.installer.workDirectories()
        #expect(directories.count == 1)
        let destinations = await rig.downloader.destinations
        #expect(destinations.count == 1)
        #expect(destinations.first?.lastPathComponent == "Gesto-0.3.0.zip")
        #expect(destinations.first?.deletingLastPathComponent().lastPathComponent == directories.first)
        #expect(await rig.downloader.assets == [archive])
        let calls = await rig.verifier.calls
        #expect(calls.count == 1)
        #expect(calls.first?.expectedVersion == newer)
        #expect(calls.first?.currentVersion == current)
        #expect(calls.first?.archive == destinations.first)
    }

    @Test("the setting off means nothing is made or downloaded")
    func settingOffIsNoOp() async {
        let rig = makeRig(enabled: false)
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .idle)
        #expect(await rig.downloader.assets.isEmpty)
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("a release without an archive is not installed")
    func noArchiveIsNoOp() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release(archive: nil))
        #expect(rig.controller.state == .idle)
        #expect(await rig.downloader.assets.isEmpty)
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("a blocker means nothing is made or downloaded and is passed on")
    func blockerIsNoOp() async {
        let rig = makeRig(installer: FakeUpdateInstaller(blocker: .translocated))
        defer { rig.installer.cleanup() }
        #expect(rig.controller.blocker() == .translocated)
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .idle)
        #expect(await rig.downloader.assets.isEmpty)
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("an unknown current version means nothing is made or downloaded")
    func unknownVersionIsNoOp() async {
        let rig = makeRig(currentVersion: .some(nil))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .idle)
        #expect(await rig.downloader.assets.isEmpty)
    }

    @Test("a caller that is already cancelled starts nothing")
    func cancelledCallerIsNoOp() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { _ = await rig.controller.prepare(info) }
        task.cancel()
        await task.value
        #expect(rig.controller.state == .idle)
        #expect(await rig.downloader.assets.isEmpty)
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("a second prepare while one is running does nothing")
    func busyIsNoOp() async {
        let downloader = FakeUpdateDownloader(suspends: true)
        let rig = makeRig(downloader: downloader)
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the download to start") { await downloader.assets.count == 1 }
        await rig.controller.prepare(info)
        #expect(await downloader.assets.count == 1)
        #expect(rig.installer.workDirectories().count == 1)
        rig.controller.cancel()
        await task.value
    }

    @Test("a work directory that cannot be made is a storage failure, before any download")
    func workDirectoryFailure() async {
        let rig = makeRig(installer: FakeUpdateInstaller(failsToMakeDirectory: true))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .failed(.storageFailed))
        #expect(await rig.downloader.assets.isEmpty)
    }

    @Test("a download failure is passed on and the work directory is removed", arguments: [
        UpdateInstallFailure.tooLarge, .unexpectedResponse, .network, .storageFailed,
    ])
    func downloadFailurePassedOn(failure: UpdateInstallFailure) async {
        let rig = makeRig(downloader: FakeUpdateDownloader(failures: [failure]))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .failed(failure))
        #expect(rig.installer.workDirectories().isEmpty)
        #expect(await rig.verifier.calls.isEmpty)
    }

    @Test("any other download error is a network failure")
    func otherDownloadErrorIsNetwork() async {
        let rig = makeRig(downloader: FakeUpdateDownloader(failures: [OtherError()]))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .failed(.network))
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("a verification failure is passed on and the work directory is removed", arguments: [
        UpdateInstallFailure.signatureInvalid, .versionMismatch, .invalidArchive,
    ])
    func verifyFailurePassedOn(failure: UpdateInstallFailure) async {
        let rig = makeRig(verifier: FakeUpdateVerifier(failure: failure))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .failed(failure))
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("any other verification error is an invalid archive")
    func otherVerifyErrorIsInvalidArchive() async {
        let rig = makeRig(verifier: FakeUpdateVerifier(failure: OtherError()))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .failed(.invalidArchive))
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("prepare works again after a failure")
    func retryAfterFailure() async {
        let rig = makeRig(downloader: FakeUpdateDownloader(failures: [OtherError()]))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .failed(.network))
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .awaitingConfirmation(newer))
        #expect(rig.installer.workDirectories().count == 1)
    }

    @Test("a caller that is cancelled while downloading ends in idle and cleans up")
    func callerCancelledWhileDownloading() async {
        let downloader = FakeUpdateDownloader(suspends: true)
        let rig = makeRig(downloader: downloader)
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the download to start") { await downloader.assets.count == 1 }
        task.cancel()
        await task.value
        #expect(rig.controller.state == .idle)
        #expect(rig.installer.workDirectories().isEmpty)
        #expect(await downloader.cancelSignals >= 1)
    }

    @Test("a state callback that cancels while downloading starts no download")
    func callbackCancelsWhileDownloading() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        let controller = rig.controller
        let log = rig.log
        controller.onStateChange = { state in
            log.states.append(state)
            if case .downloading = state { controller.cancel() }
        }
        await controller.prepare(release())
        #expect(controller.state == .idle)
        #expect(await rig.downloader.assets.isEmpty)
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("a state callback that cancels while verifying starts no verification")
    func callbackCancelsWhileVerifying() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        let controller = rig.controller
        let log = rig.log
        controller.onStateChange = { state in
            log.states.append(state)
            if state == .verifying { controller.cancel() }
        }
        await controller.prepare(release())
        #expect(controller.state == .idle)
        #expect(await rig.verifier.calls.isEmpty)
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("a caller cancelled during verification gets idle even if the verifier still delivers an app")
    func callerCancelledDuringVerification() async {
        let verifier = FakeUpdateVerifier(suspends: true, ignoresCancellation: true)
        let rig = makeRig(verifier: verifier)
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the verification to start") { await verifier.calls.count == 1 }
        task.cancel()
        await verifier.finish(call: 1)
        await task.value
        #expect(rig.controller.state == .idle)
        #expect(rig.installer.workDirectories().isEmpty)
        await rig.controller.confirm()
        #expect(await rig.installer.installCalls.isEmpty)
    }

    @Test("the same failure twice is reported once")
    func duplicateStateIsNotReportedTwice() async {
        let rig = makeRig(installer: FakeUpdateInstaller(failsToMakeDirectory: true))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        await rig.controller.prepare(release())
        #expect(rig.log.states == [.failed(.storageFailed)])
    }

    // MARK: cancel and setting

    @Test("cancel while downloading ends in idle, cancels the download and removes the directory")
    func cancelWhileDownloading() async {
        let downloader = FakeUpdateDownloader(suspends: true)
        let rig = makeRig(downloader: downloader)
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the download to start") { await downloader.assets.count == 1 }
        #expect(isDownloading(rig.controller.state, bytes: 0))
        rig.controller.cancel()
        await task.value
        #expect(rig.controller.state == .idle)
        #expect(rig.installer.workDirectories().isEmpty)
        #expect(await downloader.cancelSignals >= 1)
        #expect(await rig.verifier.calls.isEmpty)
    }

    @Test("cancel while verifying ends in idle and removes the directory")
    func cancelWhileVerifying() async {
        let verifier = FakeUpdateVerifier(suspends: true)
        let rig = makeRig(verifier: verifier)
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the verification to start") { await verifier.calls.count == 1 }
        #expect(rig.controller.state == .verifying)
        rig.controller.cancel()
        await task.value
        #expect(rig.controller.state == .idle)
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("cancel while waiting for confirmation ends in idle and a later confirm does nothing")
    func cancelWhileAwaitingConfirmation() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        rig.controller.cancel()
        #expect(rig.controller.state == .idle)
        #expect(rig.installer.workDirectories().isEmpty)
        await rig.controller.confirm()
        #expect(await rig.installer.installCalls.isEmpty)
        #expect(rig.terminations.count == 0)
    }

    @Test("a late result after a cancel is ignored and the directory stays removed")
    func lateResultAfterCancelIsIgnored() async {
        let downloader = FakeUpdateDownloader(suspends: true, ignoresCancellation: true)
        let rig = makeRig(downloader: downloader)
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the download to start") { await downloader.assets.count == 1 }
        rig.controller.cancel()
        #expect(rig.controller.state == .idle)
        await downloader.finish(call: 1)
        await task.value
        #expect(rig.controller.state == .idle)
        #expect(await rig.verifier.calls.isEmpty)
        #expect(rig.installer.workDirectories().isEmpty)
        #expect(rig.log.states.last == .idle)
        #expect(rig.log.states.count == 2)
    }

    @Test("switching the setting off cancels a download; switching it on does nothing")
    func settingOffCancels() async {
        let downloader = FakeUpdateDownloader(suspends: true)
        let rig = makeRig(downloader: downloader)
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the download to start") { await downloader.assets.count == 1 }
        rig.controller.settingDidChange(isEnabled: true)
        #expect(isDownloading(rig.controller.state, bytes: 0))
        rig.enabled.value = false
        rig.controller.settingDidChange(isEnabled: false)
        await task.value
        #expect(rig.controller.state == .idle)
        #expect(rig.installer.workDirectories().isEmpty)
    }

    @Test("switching the setting off clears a failure; cancel does too")
    func failureIsCleared() async {
        let rig = makeRig(downloader: FakeUpdateDownloader(failures: [OtherError(), OtherError()]))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .failed(.network))
        rig.controller.settingDidChange(isEnabled: false)
        #expect(rig.controller.state == .idle)
        await rig.controller.prepare(release())
        #expect(rig.controller.state == .failed(.network))
        rig.controller.cancel()
        #expect(rig.controller.state == .idle)
    }

    @Test("progress only goes forward and only for the current download")
    func progressIsMonotonicAndCurrent() async {
        let downloader = FakeUpdateDownloader(suspends: true)
        let rig = makeRig(downloader: downloader)
        defer { rig.installer.cleanup() }
        let info = release()
        let first = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the download to start") { await downloader.assets.count == 1 }

        await downloader.report(call: 1, bytes: 1000)
        await waitFor("progress of 1000 bytes") { isDownloading(rig.controller.state, bytes: 1000) }
        await downloader.report(call: 1, bytes: 500)
        await settle()
        #expect(isDownloading(rig.controller.state, bytes: 1000))
        await downloader.report(call: 1, bytes: 2_000_000)
        await waitFor("progress of 2000000 bytes") { isDownloading(rig.controller.state, bytes: 2_000_000) }

        // A new download starts from 0; the old download's late report must not touch it.
        rig.controller.cancel()
        await first.value
        let second = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the second download to start") { await downloader.assets.count == 2 }
        await downloader.report(call: 1, bytes: 2_400_000)
        await settle()
        #expect(isDownloading(rig.controller.state, bytes: 0))
        await downloader.finish(call: 2)
        await second.value
        #expect(rig.controller.state == .awaitingConfirmation(newer))
    }

    // MARK: confirm

    @Test("confirm installs the verified update and quits, keeping the directory for the helper")
    func confirmInstallsAndQuits() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        let directories = rig.installer.workDirectories()
        await rig.controller.confirm()
        #expect(rig.controller.state == .installing)
        let calls = await rig.installer.installCalls
        #expect(calls.count == 1)
        #expect(calls.first?.version == newer)
        #expect(calls.first?.appURL.lastPathComponent == "Gesto.app")
        #expect(rig.terminations.count == 1)
        #expect(rig.installer.workDirectories() == directories)
        #expect(rig.log.states.suffix(2) == [.awaitingConfirmation(newer), .installing])
    }

    @Test("a failing install is reported, cleaned up and does not quit")
    func installFailure() async {
        let rig = makeRig(installer: FakeUpdateInstaller(installError: .installFailed))
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        await rig.controller.confirm()
        #expect(rig.controller.state == .failed(.installFailed))
        #expect(rig.installer.workDirectories().isEmpty)
        #expect(rig.terminations.count == 0)
    }

    @Test("confirm without a verified update does nothing")
    func confirmOutsideConfirmation() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        await rig.controller.confirm()
        #expect(rig.controller.state == .idle)
        #expect(await rig.installer.installCalls.isEmpty)
        #expect(rig.terminations.count == 0)
    }

    @Test("cancel and the setting do not interrupt an install that is running")
    func installingCannotBeCancelled() async {
        let rig = makeRig()
        defer { rig.installer.cleanup() }
        await rig.controller.prepare(release())
        await rig.controller.confirm()
        rig.controller.cancel()
        rig.controller.settingDidChange(isEnabled: false)
        #expect(rig.controller.state == .installing)
        #expect(rig.installer.workDirectories().count == 1)
    }

    @Test("nothing interrupts an install while the swap is running")
    func installRunsUninterrupted() async {
        let installer = FakeUpdateInstaller(suspendsInstall: true)
        let rig = makeRig(installer: installer)
        defer { installer.cleanup() }
        await rig.controller.prepare(release())
        let confirming = Task { await rig.controller.confirm() }
        await waitFor("the install to start") { await installer.installCalls.count == 1 }
        #expect(rig.controller.state == .installing)

        rig.controller.cancel()
        rig.controller.settingDidChange(isEnabled: false)
        await rig.controller.confirm()
        #expect(rig.controller.state == .installing)
        #expect(installer.workDirectories().count == 1, "the swap still needs its directory")
        #expect(await installer.installCalls.count == 1, "a second confirm does not install twice")
        #expect(rig.terminations.count == 0)

        await installer.finishInstall()
        await confirming.value
        #expect(rig.terminations.count == 1)
    }

    @Test("an install that fails while running ends in a failure and cleans up")
    func runningInstallFails() async {
        let installer = FakeUpdateInstaller(installError: .installFailed, suspendsInstall: true)
        let rig = makeRig(installer: installer)
        defer { installer.cleanup() }
        await rig.controller.prepare(release())
        let confirming = Task { await rig.controller.confirm() }
        await waitFor("the install to start") { await installer.installCalls.count == 1 }
        #expect(rig.controller.state == .installing)
        await installer.finishInstall()
        await confirming.value
        #expect(rig.controller.state == .failed(.installFailed))
        #expect(installer.workDirectories().isEmpty)
        #expect(rig.terminations.count == 0)
    }

    @Test("a late result of a cancelled run leaves the run that replaced it alone", arguments: [true, false])
    func lateResultLeavesNewerRunAlone(lateResultIsFailure: Bool) async {
        let first: (any Error)? = lateResultIsFailure ? UpdateInstallFailure.network : nil
        let downloader = FakeUpdateDownloader(failures: [first, nil], suspends: true, ignoresCancellation: true)
        let rig = makeRig(downloader: downloader)
        defer { rig.installer.cleanup() }
        let info = release()

        let runOne = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the first download to start") { await downloader.assets.count == 1 }
        rig.controller.cancel()
        let runTwo = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the second download to start") { await downloader.assets.count == 2 }

        // The first download ignored the cancel and ends now, while the second one runs.
        await downloader.finish(call: 1)
        await runOne.value
        #expect(isDownloading(rig.controller.state, bytes: 0), "the second run is still downloading")
        #expect(rig.installer.workDirectories().count == 1, "only the second run's directory is left")
        #expect(await rig.verifier.calls.isEmpty)

        await downloader.finish(call: 2)
        await runTwo.value
        #expect(rig.controller.state == .awaitingConfirmation(newer))
        await rig.controller.confirm()
        #expect(await rig.installer.installCalls.count == 1)
    }

    @Test("a download that succeeds after its caller was cancelled is not verified")
    func successAfterCallerCancelled() async {
        let downloader = FakeUpdateDownloader(suspends: true, ignoresCancellation: true)
        let rig = makeRig(downloader: downloader)
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { _ = await rig.controller.prepare(info) }
        await waitFor("the download to start") { await downloader.assets.count == 1 }
        task.cancel()
        await downloader.finish(call: 1)
        await task.value
        #expect(rig.controller.state == .idle)
        #expect(await rig.verifier.calls.isEmpty)
        #expect(rig.installer.workDirectories().isEmpty)
        await rig.controller.confirm()
        #expect(await rig.installer.installCalls.isEmpty)
    }

    @Test("prepare reports true only when its own run waits for confirmation")
    func prepareReportsItsOwnResult() async {
        let ok = makeRig()
        defer { ok.installer.cleanup() }
        #expect(await ok.controller.prepare(release()))

        let failing = makeRig(downloader: FakeUpdateDownloader(failures: [OtherError()]))
        defer { failing.installer.cleanup() }
        #expect(await failing.controller.prepare(release()) == false)

        let disabled = makeRig(enabled: false)
        defer { disabled.installer.cleanup() }
        #expect(await disabled.controller.prepare(release()) == false)
    }

    @Test("a run that was cancelled reports false even when a newer run waits for confirmation")
    func cancelledRunDoesNotReportTheNewerRun() async {
        // The first verification ignores the cancel and ends only after the second run is waiting.
        let verifier = FakeUpdateVerifier(suspends: true, ignoresCancellation: true)
        let rig = makeRig(verifier: verifier)
        defer { rig.installer.cleanup() }
        let info = release()

        let runOne = Task { () -> Bool in await rig.controller.prepare(info) }
        await waitFor("the first verification to start") { await verifier.calls.count == 1 }
        rig.controller.cancel()
        let runTwo = Task { () -> Bool in await rig.controller.prepare(info) }
        await waitFor("the second verification to start") { await verifier.calls.count == 2 }
        await verifier.finish(call: 2)
        #expect(await runTwo.value)
        #expect(rig.controller.state == .awaitingConfirmation(newer))

        await verifier.finish(call: 1)
        #expect(await runOne.value == false, "the first caller must not ask for confirmation")
        #expect(rig.controller.state == .awaitingConfirmation(newer))
    }

    // MARK: pure helpers

    @Test("download failures: ours pass through, cancellation is none, the rest is a network failure")
    func downloadFailureMapping() {
        #expect(UpdateInstallController.downloadFailure(UpdateInstallFailure.tooLarge) == .tooLarge)
        #expect(UpdateInstallController.downloadFailure(CancellationError()) == nil)
        #expect(UpdateInstallController.downloadFailure(OtherError()) == .network)
    }

    @Test("verification failures: ours pass through, cancellation is none, the rest is an invalid archive")
    func verifyFailureMapping() {
        #expect(UpdateInstallController.verifyFailure(UpdateInstallFailure.signatureInvalid) == .signatureInvalid)
        #expect(UpdateInstallController.verifyFailure(CancellationError()) == nil)
        #expect(UpdateInstallController.verifyFailure(OtherError()) == .invalidArchive)
    }

    @Test("isBusy is true while an update is being prepared or installed")
    func busyTable() {
        let progress = UpdateDownloadProgress(receivedBytes: 1, totalBytes: 2)
        let table: [(UpdateInstallState, Bool)] = [
            (.idle, false),
            (.downloading(progress), true),
            (.verifying, true),
            (.awaitingConfirmation(ReleaseVersion(major: 1, minor: 0, patch: 0)!), true),
            (.installing, true),
            (.failed(.network), false),
        ]
        for (state, busy) in table {
            #expect(state.isBusy == busy, "isBusy of \(state)")
        }
    }

    @Test("the progress fraction is clamped to 0...1")
    func fractionIsClamped() {
        #expect(UpdateDownloadProgress(receivedBytes: 0, totalBytes: 0).fraction == 0)
        #expect(UpdateDownloadProgress(receivedBytes: 50, totalBytes: 100).fraction == 0.5)
        #expect(UpdateDownloadProgress(receivedBytes: 150, totalBytes: 100).fraction == 1)
        #expect(UpdateDownloadProgress(receivedBytes: -1, totalBytes: 100).fraction == 0)
        #expect(UpdateDownloadProgress(receivedBytes: 5, totalBytes: -3).fraction == 0)
    }
}
