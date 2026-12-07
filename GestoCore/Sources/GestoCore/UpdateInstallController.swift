import Foundation // URL only; available on Linux via swift-corelibs-foundation.

/// Runs the install of an update (issue #192): download, verify, wait for the user's confirmation, install.
/// Nothing starts unless `prepare` is called, which only happens when the user asks for it; there is no timer
/// and no retry. With `isEnabled()` false nothing is made or downloaded; switching the setting off, or
/// `cancel()`, stops a running download or verification, removes the work directory and goes back to `.idle`.
/// Like `UpdateCheckController`, a counter marks results of superseded runs: they only clean up.
@MainActor
public final class UpdateInstallController {
    public private(set) var state: UpdateInstallState = .idle
    /// Fires after every state change.
    public var onStateChange: (@MainActor (UpdateInstallState) -> Void)?

    private let currentVersion: ReleaseVersion?
    private let downloader: any UpdateDownloader
    private let verifier: any UpdateVerifier
    private let installer: any UpdateInstaller
    private let platform: UpdatePlatform
    private let isEnabled: @MainActor () -> Bool
    private let terminateApp: @MainActor () -> Void
    /// Incremented for every run and whenever a run is cancelled. A run whose number is no longer current
    /// was superseded and must not touch the state.
    private var generation = 0
    private var task: Task<Void, Never>?
    private var workDirectory: URL?
    private var verified: VerifiedUpdate?

    /// `currentVersion` is nil if the running app's version is unknown; then nothing is installed.
    public init(
        currentVersion: ReleaseVersion?,
        downloader: any UpdateDownloader,
        verifier: any UpdateVerifier,
        installer: any UpdateInstaller,
        isEnabled: @escaping @MainActor () -> Bool,
        terminateApp: @escaping @MainActor () -> Void,
        platform: UpdatePlatform = .macOS
    ) {
        self.platform = platform
        self.currentVersion = currentVersion
        self.downloader = downloader
        self.verifier = verifier
        self.installer = installer
        self.isEnabled = isEnabled
        self.terminateApp = terminateApp
    }

    /// Why this copy cannot replace itself, or nil.
    public func blocker() -> UpdateInstallBlocker? {
        installer.blocker()
    }

    /// Downloads and verifies the archive of `release`, then waits in `.awaitingConfirmation`. No-op unless
    /// `isEnabled()`, the release has an archive, nothing is busy, there is no blocker, the running version
    /// is known and the caller is not cancelled. Returns when the run has ended (or was cancelled).
    ///
    /// Returns true only if *this* run reached `.awaitingConfirmation` and is still the current one. A caller must
    /// not read `state` instead: a cancelled run can end while a newer run is already waiting for confirmation.
    @discardableResult
    public func prepare(_ release: ReleaseInfo) async -> Bool {
        guard isEnabled(), !Task.isCancelled, !state.isBusy,
              let package = release.updatePackage(for: platform), installer.blocker() == nil,
              let currentVersion
        else { return false }
        generation += 1
        let current = generation
        let directory: URL
        do {
            directory = try installer.makeWorkDirectory()
        } catch {
            setState(.failed(.storageFailed))
            return false
        }
        workDirectory = directory
        verified = nil
        setState(.downloading(UpdateDownloadProgress(receivedBytes: 0, totalBytes: package.archive.size)))
        // A state callback may have cancelled meanwhile: then there is nothing to run.
        guard current == generation else { return false }
        let work = Task {
            await self.run(
                package: package, directory: directory,
                expected: release.version, currentVersion: currentVersion, generation: current
            )
        }
        task = work
        await withTaskCancellationHandler {
            await work.value
        } onCancel: {
            work.cancel()
        }
        guard current == generation, case .awaitingConfirmation = state else { return false }
        return true
    }

    /// The user confirmed: replaces the app and quits. Only in `.awaitingConfirmation`. If the install fails the
    /// work directory is removed and the state is `.failed(.installFailed)`. On success the work directory
    /// stays for the relaunch helper.
    public func confirm() async {
        guard case .awaitingConfirmation = state, let update = verified, let directory = workDirectory else { return }
        setState(.installing)
        do {
            try await installer.install(update, workDirectory: directory)
        } catch {
            installer.discard(workDirectory: directory)
            workDirectory = nil
            verified = nil
            setState(.failed(.installFailed))
            return
        }
        terminateApp()
    }

    /// Stops a download, a verification or the wait for confirmation, removes the work directory and goes
    /// back to `.idle`. From `.failed` it only clears the failure. Ignored while installing: the swap cannot be
    /// interrupted halfway.
    public func cancel() {
        switch state {
        case .idle, .installing:
            return
        case .failed:
            setState(.idle)
        case .downloading, .verifying, .awaitingConfirmation:
            generation += 1
            task?.cancel()
            task = nil
            if let workDirectory { installer.discard(workDirectory: workDirectory) }
            workDirectory = nil
            verified = nil
            setState(.idle)
        }
    }

    /// Off: like `cancel()`, so no update stays prepared and no failure text stays visible. On: nothing.
    public func settingDidChange(isEnabled: Bool) {
        guard !isEnabled else { return }
        cancel()
    }

    private func run(
        package: UpdatePackage,
        directory: URL,
        expected: ReleaseVersion,
        currentVersion: ReleaseVersion,
        generation current: Int
    ) async {
        let archive = directory.appendingPathComponent(package.archiveFileName)
        var signature: URL?
        do {
            // The signature is small and comes first, without progress: a release without a usable one fails early.
            if let asset = package.signature, let name = package.signatureFileName {
                let destination = directory.appendingPathComponent(name)
                try await downloader.download(asset, to: destination) { _ in }
                signature = destination
            }
            try await downloader.download(package.archive, to: archive) { [weak self] progress in
                Task { @MainActor in self?.apply(progress, generation: current) }
            }
        } catch {
            finish(failure: Self.downloadFailure(error), directory: directory, generation: current)
            return
        }
        guard current == generation, !Task.isCancelled else {
            finish(failure: nil, directory: directory, generation: current)
            return
        }
        setState(.verifying)
        // A state callback may have cancelled meanwhile.
        guard current == generation else {
            installer.discard(workDirectory: directory)
            return
        }
        let update: VerifiedUpdate
        do {
            update = try await verifier.verify(
                DownloadedUpdate(archive: archive, signature: signature), in: directory, expectedVersion: expected, currentVersion: currentVersion
            )
        } catch {
            finish(failure: Self.verifyFailure(error), directory: directory, generation: current)
            return
        }
        guard current == generation, !Task.isCancelled else {
            finish(failure: nil, directory: directory, generation: current)
            return
        }
        verified = update
        task = nil
        setState(.awaitingConfirmation(update.version))
    }

    /// The end of a run that did not reach confirmation: always removes the work directory. The state only
    /// changes if the run is still the current one.
    private func finish(failure: UpdateInstallFailure?, directory: URL, generation current: Int) {
        installer.discard(workDirectory: directory)
        guard current == generation else { return }
        workDirectory = nil
        verified = nil
        task = nil
        setState(failure.map { .failed($0) } ?? .idle)
    }

    /// Takes a progress report only from the current download, only while downloading, and only forward:
    /// the reports arrive through unordered tasks.
    private func apply(_ progress: UpdateDownloadProgress, generation current: Int) {
        guard current == generation, case .downloading(let old) = state,
              progress.receivedBytes > old.receivedBytes
        else { return }
        setState(.downloading(progress))
    }

    /// Our own failures pass through, cancellation is no failure (nil), anything else is a network failure.
    nonisolated static func downloadFailure(_ error: any Error) -> UpdateInstallFailure? {
        if let failure = error as? UpdateInstallFailure { return failure }
        if error is CancellationError { return nil }
        return .network
    }

    /// Our own failures pass through, cancellation is no failure (nil), anything else is an invalid archive.
    nonisolated static func verifyFailure(_ error: any Error) -> UpdateInstallFailure? {
        if let failure = error as? UpdateInstallFailure { return failure }
        if error is CancellationError { return nil }
        return .invalidArchive
    }

    private func setState(_ new: UpdateInstallState) {
        guard new != state else { return }
        state = new
        onStateChange?(new)
    }
}
