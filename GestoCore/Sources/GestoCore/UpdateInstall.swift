import Foundation // URL only; available on Linux via swift-corelibs-foundation.

/// Why installing an update failed (issue #192). Each case has one German status text in GestoMac.
public enum UpdateInstallFailure: Error, Equatable, Sendable {
    /// Offline, timeout or TLS failure while downloading.
    case network
    /// GitHub answered something other than the archive: a wrong status, host, redirect or length.
    case unexpectedResponse
    /// The download is larger than the announced size.
    case tooLarge
    /// The archive cannot be unpacked or does not have the expected layout.
    case invalidArchive
    /// The app in the archive is not signed like the running app.
    case signatureInvalid
    /// The app in the archive is not the announced version, or not newer than the running one.
    case versionMismatch
    /// The app could not be replaced. The old app is unchanged.
    case installFailed
    /// The update could not be stored: no work directory, or writing the download failed (a full disk).
    case storageFailed
}

/// Why this copy of the app cannot replace itself (issue #192). Not an error: the UI offers the release
/// page instead.
public enum UpdateInstallBlocker: Equatable, Sendable {
    /// A Debug, ad-hoc or unsigned build: there is no release certificate to compare with.
    case notReleaseSigned
    /// Gatekeeper runs the app from a randomized read-only location.
    case translocated
    /// The app runs from a disk image or another read-only volume.
    case readOnlyVolume
    /// The folder of the app, or the app itself, is not writable for this user.
    case folderNotWritable
    /// Installed outside the home folder (the .deb in /usr, or /opt); only the release page is offered (issue #205).
    case systemManaged
    /// The install folder is not a Gesto folder of its own (named `gesto`, holding only `bin` and `share`): replacing
    /// it would take other files along (Linux only, issue #206).
    case notDedicatedFolder
}

/// How much of the update archive has arrived (issue #192).
public struct UpdateDownloadProgress: Equatable, Sendable {
    public let receivedBytes: Int
    public let totalBytes: Int

    public init(receivedBytes: Int, totalBytes: Int) {
        self.receivedBytes = receivedBytes
        self.totalBytes = totalBytes
    }

    /// `receivedBytes / totalBytes`, clamped to 0...1; 0 when `totalBytes` is not positive.
    public var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(max(Double(receivedBytes) / Double(totalBytes), 0), 1)
    }
}

/// An unpacked app whose signature and version were checked (issue #192).
public struct VerifiedUpdate: Equatable, Sendable {
    public let appURL: URL
    public let version: ReleaseVersion

    public init(appURL: URL, version: ReleaseVersion) {
        self.appURL = appURL
        self.version = version
    }
}

/// Where the install of an update currently stands (issue #192).
public enum UpdateInstallState: Equatable, Sendable {
    case idle
    case downloading(UpdateDownloadProgress)
    case verifying
    case awaitingConfirmation(ReleaseVersion)
    case installing
    case failed(UpdateInstallFailure)

    /// True while an update is being downloaded, verified, confirmed or installed.
    public var isBusy: Bool {
        switch self {
        case .downloading, .verifying, .awaitingConfirmation, .installing:
            return true
        case .idle, .failed:
            return false
        }
    }
}

/// Downloads the update archive (issue #192). Implementations must not retry, poll or cache.
public protocol UpdateDownloader: Sendable {
    /// Writes exactly `asset.size` bytes to `destination`. Throws `UpdateInstallFailure` (`.network`,
    /// `.unexpectedResponse`, `.tooLarge`, `.storageFailed`) or `CancellationError`. Removes `destination` on any throw.
    func download(
        _ asset: ReleaseAsset,
        to destination: URL,
        progress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) async throws
}

/// Checks a downloaded archive before anything is replaced (issue #192).
public protocol UpdateVerifier: Sendable {
    /// Unpacks `download.archive` inside `workDirectory` and returns the checked update. `download.signature` is
    /// the detached signature on Linux and nil on macOS. Throws `.invalidArchive`, `.signatureInvalid` or
    /// `.versionMismatch`, or `CancellationError`.
    func verify(
        _ download: DownloadedUpdate,
        in workDirectory: URL,
        expectedVersion: ReleaseVersion,
        currentVersion: ReleaseVersion
    ) async throws -> VerifiedUpdate
}

/// Replaces the running app (issue #192).
public protocol UpdateInstaller: Sendable {
    /// Cheap, no network. nil means this copy can replace itself.
    func blocker() -> UpdateInstallBlocker?
    /// A new private directory on the same volume as the app.
    func makeWorkDirectory() throws -> URL
    /// Swaps the app and arranges the relaunch. Throws `.installFailed`; then the old app is unchanged.
    /// On success the work directory stays: the relaunch helper removes it after Gesto has quit.
    func install(_ update: VerifiedUpdate, workDirectory: URL) async throws
    /// Deletes the directory. Idempotent, never throws.
    func discard(workDirectory: URL)
}
