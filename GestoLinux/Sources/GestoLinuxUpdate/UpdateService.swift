#if os(Linux)
import Foundation
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// The work of the update helper (issue #207). It keeps GestoCore's `UpdateCheckController` and
/// `UpdateInstallController` (the same state machines the macOS app uses, here with the Linux package), maps
/// their states to the status message, and says when it has nothing left to do (`onRest`), so the helper ends and
/// its memory is freed. With the setting off the transport and the downloader are never called. While an update
/// waits for the user's confirmation the helper stays alive: the downloaded and verified files are in its work
/// folder and are removed when the user cancels, the setting goes off or the connection ends.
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
    private let install: UpdateInstallController
    private let installer: any UpdateInstaller
    private let flag = EnabledFlag()
    private let isDebianPackage: Bool
    /// `true` from the install command until its check, download and verification have ended. Without it the
    /// helper would rest (and exit) as soon as the fresh check finishes, before the download has started.
    private var isPreparingInstall = false
    /// An install that was asked for while a check runs: it starts when the check has ended (issue #207).
    private var isInstallPending = false
    /// Set as soon as a check is asked for, before its task has started: the controller's own state lags behind.
    private var isCheckInFlight = false

    /// `requestRestart` is called after the swap succeeded: the helper tells the agent to restart Gesto and ends.
    public init(
        currentVersion: ReleaseVersion?,
        transport: any ReleaseFeedTransport,
        downloader: any UpdateDownloader,
        verifier: any UpdateVerifier,
        installer: any UpdateInstaller,
        isDebianPackage: Bool,
        requestRestart: @escaping @MainActor () -> Void
    ) {
        self.installer = installer
        self.isDebianPackage = isDebianPackage
        status = UpdateStatusMapping.message(
            check: .idle, install: .idle, blocker: installer.blocker(), isDebianPackage: isDebianPackage, installable: false
        )
        let flag = flag
        check = UpdateCheckController(
            currentVersion: currentVersion, transport: transport, isEnabled: { flag.isEnabled }
        )
        install = UpdateInstallController(
            currentVersion: currentVersion,
            downloader: downloader,
            verifier: verifier,
            installer: installer,
            isEnabled: { flag.isEnabled },
            terminateApp: requestRestart,
            platform: .linux
        )
        check.onStateChange = { [weak self] _ in self?.stateChanged() }
        install.onStateChange = { [weak self] _ in self?.stateChanged() }
    }

    public func handle(_ command: UpdateCommand) {
        switch command {
        case .setEnabled(let enabled):
            flag.isEnabled = enabled
            check.settingDidChange(isEnabled: enabled)
            install.settingDidChange(isEnabled: enabled)
            if !enabled {
                isInstallPending = false
                restIfIdle()
            }
        case .checkAtLaunch:
            runCheck { await $0.checkAtLaunch() }
        case .checkNow:
            runCheck { await $0.checkNow() }
        case .install:
            runInstall()
        case .confirm:
            let install = install
            Task { @MainActor [weak self] in
                await install.confirm()
                self?.restIfIdle()
            }
        case .cancel:
            isInstallPending = false
            install.cancel()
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
            downloader: LinuxReleaseAssetDownloader(appVersion: version?.description),
            // Without a key or a pin in the install the path is empty and every verification fails: nothing unsigned is installed.
            verifier: LinuxUpdateVerifier(
                keyringPath: LinuxPaths.updateKeyFile(executablePath: executablePath) ?? "",
                fingerprintPath: LinuxPaths.updateFingerprintFile(executablePath: executablePath) ?? ""
            ),
            installer: HomeInstallUpdater(inspector: inspector, environment: environment),
            isDebianPackage: inspector.isDebianPackage,
            requestRestart: requestRestart
        )
    }

    private func runCheck(_ operation: @escaping @MainActor (UpdateCheckController) async -> Void) {
        let check = check
        isCheckInFlight = true
        Task { @MainActor [weak self] in
            await operation(check)
            guard let self else { return }
            self.isCheckInFlight = false
            if self.isInstallPending {
                self.isInstallPending = false
                self.runInstall()
            } else {
                self.restIfIdle()
            }
        }
    }

    /// A fresh check first, so the release that is downloaded is the newest one and not what an earlier check saw;
    /// then the download and the verification. Nothing is downloaded with a blocker or without a Linux package.
    private func runInstall() {
        guard !install.state.isBusy, !isPreparingInstall else { return }
        // A check that runs now is awaited: the install starts when it has ended (runCheck resumes it).
        guard !isCheckInFlight, check.state != .checking else {
            isInstallPending = true
            return
        }
        isPreparingInstall = true
        let check = check
        let install = install
        let installer = installer
        Task { @MainActor [weak self] in
            await check.checkNow()
            if case .finished(.updateAvailable(let info)) = check.state,
               installer.blocker() == nil,
               info.updatePackage(for: .linux) != nil {
                _ = await install.prepare(info)
            }
            self?.isPreparingInstall = false
            self?.restIfIdle()
        }
    }

    private func stateChanged() {
        var installable = false
        if case .finished(.updateAvailable(let info)) = check.state {
            installable = info.updatePackage(for: .linux) != nil
        }
        status = UpdateStatusMapping.message(
            check: check.state, install: install.state, blocker: installer.blocker(),
            isDebianPackage: isDebianPackage, installable: installable
        )
        onStatus?(status)
        restIfIdle()
    }

    /// Rests unless a check runs or an update is being prepared, downloaded, verified, confirmed or installed.
    private func restIfIdle() {
        guard !isCheckInFlight, check.state != .checking, !isPreparingInstall, !isInstallPending, !install.state.isBusy else {
            return
        }
        onRest?()
    }
}
#endif
