/// A request to the update helper, sent by the agent on behalf of the settings window or the daemon's setting
/// (issue #207). Pure data: this module imports nothing.
public enum UpdateCommand: Equatable, Sendable {
    /// The "check for updates" setting. Off cancels everything that runs.
    case setEnabled(Bool)
    /// The check once per start of Gesto.
    case checkAtLaunch
    case checkNow
    case install
    /// The user confirmed the restart.
    case confirm
    case cancel
}

/// What the update helper reports back (issue #207).
public enum UpdateEvent: Equatable, Sendable {
    case status(UpdateStatusMessage)
    /// The new version is in place and the helper asks Gesto to quit; a relaunch script starts it again.
    case restartRequested
}

/// A snapshot of the update state for the tray and the settings window (issue #207). It carries no URLs,
/// paths or release texts, only versions that passed `UpdateWireFormat`'s check.
public struct UpdateStatusMessage: Equatable, Sendable {
    public enum CheckFailure: String, CaseIterable, Sendable {
        case network, rateLimited, unexpectedResponse, unknownCurrentVersion
        /// The agent could not start the update helper, or it ended without a word.
        case helperUnavailable
    }

    public enum InstallFailure: String, CaseIterable, Sendable {
        case network, unexpectedResponse, tooLarge, invalidArchive, signatureInvalid, versionMismatch
        case installFailed, storageFailed
    }

    public enum Check: Equatable, Sendable {
        case idle
        case checking
        /// A newer release. `installable` says whether this installation can install it by itself.
        case available(version: String, installable: Bool)
        case upToDate(version: String)
        case noPublishedRelease
        case failed(CheckFailure)
    }

    public enum Install: Equatable, Sendable {
        case idle
        case downloading(received: Int, total: Int)
        case verifying
        case awaitingConfirmation(version: String)
        case installing
        case failed(InstallFailure)
    }

    /// Why this installation cannot replace itself; `.none` means it can.
    public enum Blocker: String, CaseIterable, Sendable {
        case none, systemManaged, notReleaseSigned, readOnlyVolume, folderNotWritable, notDedicatedFolder
    }

    public let check: Check
    public let install: Install
    public let blocker: Blocker
    /// True for the .deb in /usr: the settings window then shows the `apt` command.
    public let isDebianPackage: Bool

    public init(check: Check, install: Install, blocker: Blocker, isDebianPackage: Bool) {
        self.check = check
        self.install = install
        self.blocker = blocker
        self.isDebianPackage = isDebianPackage
    }

    /// Nothing checked, nothing running, no blocker known.
    public static let initial = UpdateStatusMessage(check: .idle, install: .idle, blocker: .none, isDebianPackage: false)
}
