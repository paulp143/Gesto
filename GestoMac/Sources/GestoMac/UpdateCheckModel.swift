import AppKit
import GestoCore
import Observation
import os

/// UI mirror of the opt-in update check (issue #133): the state for the settings pane and the status
/// menu, the German texts, and opening the release page. All checking logic lives in
/// `UpdateCheckController`; with the setting off it never reaches the network. It also owns the
/// `UpdateInstallModel` (issue #196), so the views reach both through one object and the setting reaches both.
@MainActor
@Observable
final class UpdateCheckModel {
    private(set) var state: UpdateCheckState
    /// Downloads, verifies and installs the update that this model found.
    let install: UpdateInstallModel
    @ObservationIgnored private let controller: UpdateCheckController
    @ObservationIgnored private let openURL: @MainActor (URL) -> Void
    /// The last value of the setting that was passed on, so unrelated settings changes do not reach the controller.
    /// `nil` until the first change, which is always passed on: the model does not know the initial value.
    @ObservationIgnored private var forwardedEnabled: Bool?
    private static let logger = Logger(subsystem: "com.gesto.app", category: "update")

    init(controller: UpdateCheckController, install: UpdateInstallModel, openURL: @escaping @MainActor (URL) -> Void) {
        self.controller = controller
        self.install = install
        self.openURL = openURL
        self.state = controller.state
        controller.onStateChange = { [weak self] new in
            self?.state = new
            if case .finished(.failed(let failure)) = new {
                // Only the case name is logged, never the URL or the response.
                Self.logger.info("update check failed: \(String(describing: failure), privacy: .public)")
            }
        }
    }

    /// Production wiring: the version from the Info dictionary, the GitHub transport, the gate on
    /// `settings.checksForUpdates`, the install model and `NSWorkspace` to open the release page. Tests pass a
    /// fake `transport` or `install`; the gate stays the production one.
    static func live(
        settings: SettingsModel,
        infoDictionary: [String: Any]?,
        transport: (any ReleaseFeedTransport)? = nil,
        install: UpdateInstallModel? = nil
    ) -> UpdateCheckModel {
        let version = AppVersion.shortVersion(in: infoDictionary)
        let currentVersion = version.flatMap { ReleaseVersion($0) }
        let controller = UpdateCheckController(
            currentVersion: currentVersion,
            transport: transport ?? GitHubReleaseFeedTransport(appVersion: version),
            isEnabled: { [weak settings] in settings?.checksForUpdates ?? false }
        )
        return UpdateCheckModel(
            controller: controller,
            install: install ?? UpdateInstallModel.live(settings: settings, currentVersion: currentVersion, appVersion: version),
            openURL: { NSWorkspace.shared.open($0) }
        )
    }

    /// The newer release, if the last check found one.
    var availableUpdate: ReleaseInfo? { state.availableUpdate }

    /// Once per launch; does nothing while the setting is off.
    func checkAtLaunch() async {
        await controller.checkAtLaunch()
    }

    /// "Jetzt prüfen"; does nothing while the setting is off. The error of an earlier install attempt goes away
    /// with it, so it does not stay next to a fresh result. A running install is left alone.
    func checkNow() async {
        if case .failed = install.state { install.cancel() }
        await controller.checkNow()
    }

    /// Forwards a change of the update check setting; switching it off clears the update hint and stops an
    /// install. Other settings changes are ignored.
    func settingsDidChange(_ settings: GestoSettings) {
        guard settings.checksForUpdates != forwardedEnabled else { return }
        forwardedEnabled = settings.checksForUpdates
        controller.settingDidChange(isEnabled: settings.checksForUpdates)
        install.settingDidChange(isEnabled: settings.checksForUpdates)
    }

    /// Opens the release page in the browser. Does nothing without an available update.
    func openReleasePage() {
        guard let url = availableUpdate?.pageURL else { return }
        openURL(url)
    }

    static let sectionTitle = "Updates"
    static let sectionSymbol = "arrow.down.circle"
    static var toggleTitle: String { Localization.text(de: "Nach Updates suchen", en: "Check for Updates") }
    static var toggleHint: String {
        Localization.text(
            de: "Beim Start und auf Knopfdruck fragt Gesto per HTTPS bei GitHub nach der neuesten Version. GitHub sieht dabei deine IP-Adresse. Sonst wird nichts gesendet. Ein Update lädt Gesto nur, wenn du „Jetzt installieren“ drückst.",
            en: "On launch and when you press the button, Gesto asks GitHub over HTTPS for the latest version. GitHub sees your IP address. Nothing else is sent. Gesto downloads an update only when you press “Install Now”."
        )
    }
    static var checkNowTitle: String { Localization.text(de: "Jetzt prüfen", en: "Check Now") }
    static var openPageTitle: String { Localization.text(de: "Download-Seite öffnen", en: "Open Download Page") }

    /// `true` if "Jetzt prüfen" must be disabled: the setting is off, a check is already running, or an install
    /// is busy (a new check would only replace the release that is being installed).
    static func checkNowDisabled(settingEnabled: Bool, state: UpdateCheckState, installBusy: Bool = false) -> Bool {
        !settingEnabled || state == .checking || installBusy
    }

    /// One short status line for the settings pane; `nil` while nothing was checked.
    static func statusText(for state: UpdateCheckState) -> String? {
        switch state {
        case .idle:
            return nil
        case .checking:
            return Localization.text(de: "Suche nach Updates …", en: "Checking for updates …")
        case .finished(let outcome):
            switch outcome {
            case .updateAvailable(let release):
                return Localization.text(de: "Gesto \(release.version) ist verfügbar.", en: "Gesto \(release.version) is available.")
            case .upToDate(let version):
                return Localization.text(de: "Gesto ist aktuell (\(version)).", en: "Gesto is up to date (\(version)).")
            case .noPublishedRelease:
                return Localization.text(de: "Noch keine veröffentlichte Version gefunden.", en: "No published version found yet.")
            case .failed(.network):
                return Localization.text(de: "Keine Verbindung zu GitHub. Später erneut versuchen.", en: "No connection to GitHub. Try again later.")
            case .failed(.rateLimited):
                return Localization.text(de: "GitHub begrenzt gerade die Anfragen. Später erneut versuchen.", en: "GitHub is currently limiting requests. Try again later.")
            case .failed(.unexpectedResponse):
                return Localization.text(de: "Die Antwort von GitHub war unerwartet.", en: "The response from GitHub was unexpected.")
            case .failed(.unknownCurrentVersion):
                return Localization.text(de: "Die eigene Version ist unbekannt.", en: "The version of this app is unknown.")
            }
        }
    }

    /// Status menu entry for an available update.
    static func menuTitle(for release: ReleaseInfo) -> String {
        Localization.text(
            de: "Update verfügbar: Gesto \(release.version) …",
            en: "Update available: Gesto \(release.version) …"
        )
    }
}
