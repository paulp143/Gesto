import AppKit
import GestoCore
import Observation
import os

/// What the update section of the settings and the status menu show for an update that was found (issue #196).
/// One value for both places, so what is decided here is what both show, and a test can read it: SwiftUI's
/// rendered texts cannot be read in a unit test.
enum UpdateInstallPresentation: Equatable {
    /// No install is running: the buttons, and the error of the last attempt if it failed.
    /// `canInstall` is whether "Jetzt installieren" is offered; the release page is always offered.
    case offer(canInstall: Bool, failure: String?)
    /// An install is running: its status line, the value of the progress bar (nil: indeterminate) and whether
    /// "Abbrechen" does anything.
    case progress(text: String, fraction: Double?, canCancel: Bool)
}

/// UI mirror of the update install (issue #196): the state for the settings pane and the status menu, the
/// German texts, the confirmation dialog, and the fallback to the release page. All install logic lives in
/// `UpdateInstallController`; nothing here runs unless the user clicks "Jetzt installieren".
@MainActor
@Observable
final class UpdateInstallModel {
    private(set) var state: UpdateInstallState
    @ObservationIgnored private let controller: UpdateInstallController
    @ObservationIgnored private let confirmRestart: @MainActor (ReleaseVersion) -> Bool
    @ObservationIgnored private let openURL: @MainActor (URL) -> Void
    /// What the views already learned about the blocker, so they do not ask the system on every redraw.
    @ObservationIgnored private var cachedBlocker: CachedBlocker?
    private static let logger = Logger(subsystem: "com.gesto.app", category: "update")

    private struct CachedBlocker {
        let blocker: UpdateInstallBlocker?
    }

    /// `confirmRestart` asks the user before Gesto quits; `openURL` opens the release page when installing is not
    /// possible.
    init(
        controller: UpdateInstallController,
        confirmRestart: @escaping @MainActor (ReleaseVersion) -> Bool,
        openURL: @escaping @MainActor (URL) -> Void
    ) {
        self.controller = controller
        self.confirmRestart = confirmRestart
        self.openURL = openURL
        self.state = controller.state
        controller.onStateChange = { [weak self] new in
            self?.state = new
            if case .failed(let failure) = new {
                // Only the case name is logged, never the URL or the response.
                Self.logger.info("update install failed: \(String(describing: failure), privacy: .public)")
            }
        }
    }

    /// Production wiring (issue #196): the GitHub downloader, the verifier and installer that use the signature
    /// of the running app, the gate on `settings.checksForUpdates` and `AppTermination` to quit from the main run
    /// loop after the swap (issue #234). Tests pass a fake `downloader` or `installer` so they never reach the
    /// network or a real app; the gate and everything else stay the production ones.
    static func live(
        settings: SettingsModel,
        currentVersion: ReleaseVersion?,
        appVersion: String?,
        downloader: (any UpdateDownloader)? = nil,
        installer: (any UpdateInstaller)? = nil
    ) -> UpdateInstallModel {
        let controller = UpdateInstallController(
            currentVersion: currentVersion,
            downloader: downloader ?? GitHubReleaseAssetDownloader(appVersion: appVersion),
            verifier: UpdateArchiveVerifier(requirementText: RunningAppSigning.releaseRequirementText),
            installer: installer ?? AppBundleInstaller(
                bundleURL: Bundle.main.bundleURL,
                processIdentifier: getpid(),
                requirementText: RunningAppSigning.releaseRequirementText
            ),
            isEnabled: { [weak settings] in settings?.checksForUpdates ?? false },
            terminateApp: { AppTermination.terminateFromMainRunLoop() }
        )
        return UpdateInstallModel(
            controller: controller,
            confirmRestart: { UpdateInstallModel.confirmWithAlert($0) },
            openURL: { NSWorkspace.shared.open($0) }
        )
    }

    /// True while an update is being downloaded, verified, confirmed or installed.
    var isBusy: Bool { state.isBusy }

    /// Whether "Jetzt installieren" is offered: the release has an archive and this copy can replace itself.
    /// The blocker (signature, location, write access) is read once and kept.
    func canInstall(_ release: ReleaseInfo) -> Bool {
        guard release.installArchive != nil else { return false }
        if cachedBlocker == nil {
            cachedBlocker = CachedBlocker(blocker: controller.blocker())
        }
        return cachedBlocker?.blocker == nil
    }

    /// What the views show for `release`.
    func presentation(for release: ReleaseInfo) -> UpdateInstallPresentation {
        Self.presentation(for: state, canInstall: canInstall(release))
    }

    /// The decision behind `presentation(for:)`, from the state alone.
    static func presentation(for state: UpdateInstallState, canInstall: Bool) -> UpdateInstallPresentation {
        guard state.isBusy else {
            return .offer(canInstall: canInstall, failure: menuFailureTitle(for: state))
        }
        return .progress(
            text: statusText(for: state) ?? "",
            fraction: progressFraction(for: state),
            // The swap cannot be interrupted halfway.
            canCancel: state != .installing
        )
    }

    /// "Jetzt installieren". If this copy cannot replace itself, or the release has no archive, the release page
    /// opens instead. Otherwise: download, verify, ask, install. A declined dialog discards the download.
    func install(_ release: ReleaseInfo) async {
        guard !isBusy else { return }
        guard release.installArchive != nil, controller.blocker() == nil else {
            openURL(release.pageURL)
            return
        }
        // Only the result of this run counts: another run may have started meanwhile and be waiting itself.
        guard await controller.prepare(release), case .awaitingConfirmation(let version) = controller.state else { return }
        if confirmRestart(version) {
            await controller.confirm()
        } else {
            controller.cancel()
        }
    }

    /// "Abbrechen" while downloading or verifying; also clears a failure.
    func cancel() {
        controller.cancel()
    }

    /// Switching the update setting off stops a running install and clears a failure.
    func settingDidChange(isEnabled: Bool) {
        controller.settingDidChange(isEnabled: isEnabled)
    }

    // MARK: Dialog

    /// Asks before Gesto quits. Gesto is a menu-bar app, so activating it is only a request: the dialog also
    /// floats above other windows, because the download may have taken long enough for the user to be elsewhere.
    static func confirmWithAlert(_ version: ReleaseVersion) -> Bool {
        NSApp.activate()
        return makeConfirmationAlert(for: version).runModal() == .alertFirstButtonReturn
    }

    static func makeConfirmationAlert(for version: ReleaseVersion) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = confirmTitle(for: version)
        alert.informativeText = confirmMessage
        alert.addButton(withTitle: confirmButton)
        alert.addButton(withTitle: cancelTitle)
        alert.window.level = .floating
        return alert
    }

    // MARK: Texts

    static let installTitle = "Jetzt installieren"
    static let cancelTitle = "Abbrechen"
    static let progressRowTitle = "Update"
    static let menuCancelTitle = "Update abbrechen"
    static let confirmMessage = "Gesto wird beendet und neu gestartet."
    static let confirmButton = "Installieren und neu starten"

    static func confirmTitle(for version: ReleaseVersion) -> String {
        "Gesto \(version) installieren?"
    }

    /// One short status line for the settings pane; nil while nothing is going on.
    static func statusText(for state: UpdateInstallState) -> String? {
        switch state {
        case .idle:
            return nil
        case .downloading(let progress):
            return "Lädt das Update … \(percent(of: progress)) %"
        case .verifying:
            return "Prüft das Update …"
        case .awaitingConfirmation:
            return "Update geprüft, wartet auf Bestätigung."
        case .installing:
            return "Installiert das Update …"
        case .failed(let failure):
            switch failure {
            case .network:
                return "Das Update konnte nicht geladen werden. Später erneut versuchen."
            case .unexpectedResponse:
                return "GitHub hat das Update nicht wie erwartet geliefert."
            case .tooLarge:
                return "Das Update ist größer als angekündigt und wurde verworfen."
            case .invalidArchive:
                return "Das Update-Paket ist beschädigt und wurde verworfen."
            case .signatureInvalid:
                return "Die Signatur des Updates passt nicht zu Gesto. Es wurde nicht installiert."
            case .versionMismatch:
                return "Die Version im Update passt nicht. Es wurde nicht installiert."
            case .installFailed:
                return "Gesto konnte nicht ersetzt werden. Die bisherige Version bleibt."
            case .storageFailed:
                return "Das Update konnte nicht gespeichert werden. Ist genug Speicherplatz frei?"
            }
        }
    }

    /// The value of the progress bar; nil means no bar or an indeterminate one.
    static func progressFraction(for state: UpdateInstallState) -> Double? {
        if case .downloading(let progress) = state { return progress.fraction }
        return nil
    }

    /// Status menu entry for an update that can be installed.
    static func menuInstallTitle(for release: ReleaseInfo) -> String {
        "Update installieren: Gesto \(release.version) …"
    }

    /// The disabled status line in the menu while an install is running; nil when none is.
    static func menuProgressTitle(for state: UpdateInstallState) -> String? {
        switch state {
        case .downloading(let progress):
            return "Update wird geladen … \(percent(of: progress)) %"
        case .verifying:
            return "Update wird geprüft …"
        case .awaitingConfirmation:
            return "Update wartet auf Bestätigung"
        case .installing:
            return "Update wird installiert …"
        case .idle, .failed:
            return nil
        }
    }

    /// The failure text for the status menu, where there is no settings pane to show it in; nil unless failed.
    static func menuFailureTitle(for state: UpdateInstallState) -> String? {
        if case .failed = state { return statusText(for: state) }
        return nil
    }

    /// Whole percent, from integers so that 29 % does not turn into 28 % by rounding error.
    private static func percent(of progress: UpdateDownloadProgress) -> Int {
        guard progress.totalBytes > 0 else { return 0 }
        return min(max(progress.receivedBytes * 100 / progress.totalBytes, 0), 100)
    }
}
