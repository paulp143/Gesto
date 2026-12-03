#if os(Linux)
import Foundation
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// The work of the update helper (issue #207). In this step it only checks: it keeps GestoCore's
/// `UpdateCheckController`, maps its state to the status message, and says when it has nothing left to do
/// (`onRest`), so the helper ends and its memory is freed. With the setting off the transport is never called.
@MainActor
public final class UpdateService {
    /// The controller asks this on every check; a class so `init` can hand it over before `self` exists.
    @MainActor
    private final class EnabledFlag {
        var isEnabled = false
    }

    public var onStatus: (@MainActor (UpdateStatusMessage) -> Void)?
    /// Called when nothing runs and nothing waits: the helper may end.
    public var onRest: (@MainActor () -> Void)?
    public private(set) var status: UpdateStatusMessage

    private let check: UpdateCheckController
    private let flag = EnabledFlag()
    private let blocker: UpdateInstallBlocker?
    private let isDebianPackage: Bool

    /// `requestRestart` is for the install path (a later step); the check never calls it.
    public init(
        currentVersion: ReleaseVersion?,
        transport: any ReleaseFeedTransport,
        blocker: UpdateInstallBlocker?,
        isDebianPackage: Bool,
        requestRestart: @escaping @MainActor () -> Void
    ) {
        self.blocker = blocker
        self.isDebianPackage = isDebianPackage
        status = UpdateStatusMapping.message(
            check: .idle, install: .idle, blocker: blocker, isDebianPackage: isDebianPackage, installable: false
        )
        let flag = flag
        check = UpdateCheckController(
            currentVersion: currentVersion, transport: transport, isEnabled: { flag.isEnabled }
        )
        check.onStateChange = { [weak self] state in self?.checkStateChanged(state) }
    }

    public func handle(_ command: UpdateCommand) {
        switch command {
        case .setEnabled(let enabled):
            flag.isEnabled = enabled
            check.settingDidChange(isEnabled: enabled)
            if !enabled { restIfIdle() }
        case .checkAtLaunch:
            runCheck { await $0.checkAtLaunch() }
        case .checkNow:
            runCheck { await $0.checkNow() }
        case .install, .confirm, .cancel:
            // The install path arrives in a later step; until then there is nothing to do.
            restIfIdle()
        }
    }

    /// The agent closed the connection or asked the helper to end: stop everything and rest.
    public func inputEnded() {
        handle(.setEnabled(false))
        onRest?()
    }

    /// The service of the real helper: the version and the blocker come from the install the helper runs from.
    public static func live(
        executablePath: String,
        environment: [String: String],
        requestRestart: @escaping @MainActor () -> Void
    ) -> UpdateService {
        let versionText = LinuxPaths.versionFile(executablePath: executablePath).flatMap {
            try? String(contentsOfFile: $0, encoding: .utf8)
        }
        let version = LinuxPaths.releaseVersion(fileText: versionText)
        let inspector = LinuxInstallInspector(executablePath: executablePath, environment: environment)
        return UpdateService(
            currentVersion: version,
            transport: LinuxReleaseFeedTransport(appVersion: version?.description),
            blocker: inspector.blocker(),
            isDebianPackage: inspector.isDebianPackage,
            requestRestart: requestRestart
        )
    }

    private func runCheck(_ operation: @escaping @MainActor (UpdateCheckController) async -> Void) {
        let check = check
        Task { @MainActor [weak self] in
            await operation(check)
            self?.restIfIdle()
        }
    }

    private func checkStateChanged(_ state: UpdateCheckState) {
        status = UpdateStatusMapping.message(
            check: state, install: .idle, blocker: blocker, isDebianPackage: isDebianPackage, installable: false
        )
        onStatus?(status)
        restIfIdle()
    }

    private func restIfIdle() {
        guard check.state != .checking else { return }
        onRest?()
    }
}
#endif
