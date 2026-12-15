import GestoAgentProtocol
import GestoCore

/// Turns the update state of GestoCore into the status message of the wire protocol (issue #207) and
/// words the tray entry. Pure; the `switch`es have no `default`, so a new state is a compile error here.
public enum UpdateStatusMapping {
    /// `installable` says whether the release carries a package this installation could install (the Linux
    /// tarball); it is a parameter so the check works before the self-install exists. An available update
    /// is only installable without a blocker.
    public static func message(
        check: UpdateCheckState,
        install: UpdateInstallState,
        blocker: UpdateInstallBlocker?,
        isDebianPackage: Bool,
        installable: Bool
    ) -> UpdateStatusMessage {
        UpdateStatusMessage(
            check: checkMessage(check, installable: installable && blocker == nil),
            install: installMessage(install),
            blocker: blockerMessage(blocker),
            isDebianPackage: isDebianPackage
        )
    }

    /// The text of the tray entry that points at an update; `nil` when there is nothing to point at.
    public static func trayLabel(for status: UpdateStatusMessage) -> String? {
        if case .awaitingConfirmation(let version) = status.install {
            return Localization.text(de: "Update bereit: Gesto \(version) …", en: "Update ready: Gesto \(version) …")
        }
        if case .available(let version, _) = status.check {
            return Localization.text(de: "Update verfügbar: Gesto \(version) …", en: "Update available: Gesto \(version) …")
        }
        return nil
    }

    private static func checkMessage(_ check: UpdateCheckState, installable: Bool) -> UpdateStatusMessage.Check {
        switch check {
        case .idle:
            return .idle
        case .checking:
            return .checking
        case .finished(let outcome):
            switch outcome {
            case .updateAvailable(let info):
                return .available(version: info.version.description, installable: installable)
            case .upToDate(let version):
                return .upToDate(version: version.description)
            case .noPublishedRelease:
                return .noPublishedRelease
            case .failed(let failure):
                switch failure {
                case .network: return .failed(.network)
                case .rateLimited: return .failed(.rateLimited)
                case .unexpectedResponse: return .failed(.unexpectedResponse)
                case .unknownCurrentVersion: return .failed(.unknownCurrentVersion)
                }
            }
        }
    }

    private static func installMessage(_ install: UpdateInstallState) -> UpdateStatusMessage.Install {
        switch install {
        case .idle:
            return .idle
        case .downloading(let progress):
            return .downloading(received: progress.receivedBytes, total: progress.totalBytes)
        case .verifying:
            return .verifying
        case .awaitingConfirmation(let version):
            return .awaitingConfirmation(version: version.description)
        case .installing:
            return .installing
        case .failed(let failure):
            switch failure {
            case .network: return .failed(.network)
            case .unexpectedResponse: return .failed(.unexpectedResponse)
            case .tooLarge: return .failed(.tooLarge)
            case .invalidArchive: return .failed(.invalidArchive)
            case .signatureInvalid: return .failed(.signatureInvalid)
            case .versionMismatch: return .failed(.versionMismatch)
            case .installFailed: return .failed(.installFailed)
            case .storageFailed: return .failed(.storageFailed)
            }
        }
    }

    /// `translocated` is a macOS Gatekeeper case that Linux never produces; it reads as the nearest one, a
    /// location that cannot be replaced.
    private static func blockerMessage(_ blocker: UpdateInstallBlocker?) -> UpdateStatusMessage.Blocker {
        switch blocker {
        case nil: return .none
        case .systemManaged?: return .systemManaged
        case .notReleaseSigned?: return .notReleaseSigned
        case .readOnlyVolume?, .translocated?: return .readOnlyVolume
        case .folderNotWritable?: return .folderNotWritable
        case .notDedicatedFolder?: return .notDedicatedFolder
        }
    }
}
