import AppKit
import GestoCore
import Observation
import os

/// UI mirror of the opt-in update check (issue #133): the state for the settings pane and the status
/// menu, the German texts, and opening the release page. All checking logic lives in
/// `UpdateCheckController`; with the setting off it never reaches the network.
@MainActor
@Observable
final class UpdateCheckModel {
    private(set) var state: UpdateCheckState
    @ObservationIgnored private let controller: UpdateCheckController
    @ObservationIgnored private let openURL: @MainActor (URL) -> Void
    /// The last value of the setting that was passed on, so unrelated settings changes do not reach the controller.
    /// `nil` until the first change, which is always passed on: the model does not know the initial value.
    @ObservationIgnored private var forwardedEnabled: Bool?
    private static let logger = Logger(subsystem: "com.gesto.app", category: "update")

    init(controller: UpdateCheckController, openURL: @escaping @MainActor (URL) -> Void) {
        self.controller = controller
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
    /// `settings.checksForUpdates` and `NSWorkspace` to open the release page. Tests pass a fake
    /// `transport`; the gate stays the production one.
    static func live(
        settings: SettingsModel,
        infoDictionary: [String: Any]?,
        transport: (any ReleaseFeedTransport)? = nil
    ) -> UpdateCheckModel {
        let version = AppVersion.shortVersion(in: infoDictionary)
        let controller = UpdateCheckController(
            currentVersion: version.flatMap { ReleaseVersion($0) },
            transport: transport ?? GitHubReleaseFeedTransport(appVersion: version),
            isEnabled: { [weak settings] in settings?.checksForUpdates ?? false }
        )
        return UpdateCheckModel(controller: controller, openURL: { NSWorkspace.shared.open($0) })
    }

    /// The newer release, if the last check found one.
    var availableUpdate: ReleaseInfo? { state.availableUpdate }

    /// Once per launch; does nothing while the setting is off.
    func checkAtLaunch() async {
        await controller.checkAtLaunch()
    }

    /// "Jetzt prüfen"; does nothing while the setting is off.
    func checkNow() async {
        await controller.checkNow()
    }

    /// Forwards a change of the update check setting; switching it off clears the update hint. Other settings
    /// changes are ignored.
    func settingsDidChange(_ settings: GestoSettings) {
        guard settings.checksForUpdates != forwardedEnabled else { return }
        forwardedEnabled = settings.checksForUpdates
        controller.settingDidChange(isEnabled: settings.checksForUpdates)
    }

    /// Opens the release page in the browser. Does nothing without an available update.
    func openReleasePage() {
        guard let url = availableUpdate?.pageURL else { return }
        openURL(url)
    }

    static let sectionTitle = "Updates"
    static let sectionSymbol = "arrow.down.circle"
    static let toggleTitle = "Nach Updates suchen"
    static let toggleHint = "Beim Start und auf Knopfdruck fragt Gesto per HTTPS bei GitHub nach der neuesten Version. GitHub sieht dabei deine IP-Adresse. Sonst wird nichts gesendet, und nichts wird automatisch geladen."
    static let checkNowTitle = "Jetzt prüfen"
    static let openPageTitle = "Download-Seite öffnen"

    /// `true` if "Jetzt prüfen" must be disabled: the setting is off, or a check is already running.
    static func checkNowDisabled(settingEnabled: Bool, state: UpdateCheckState) -> Bool {
        !settingEnabled || state == .checking
    }

    /// One short status line for the settings pane; `nil` while nothing was checked.
    static func statusText(for state: UpdateCheckState) -> String? {
        switch state {
        case .idle:
            return nil
        case .checking:
            return "Suche nach Updates …"
        case .finished(let outcome):
            switch outcome {
            case .updateAvailable(let release):
                return "Gesto \(release.version) ist verfügbar."
            case .upToDate(let version):
                return "Gesto ist aktuell (\(version))."
            case .noPublishedRelease:
                return "Noch keine veröffentlichte Version gefunden."
            case .failed(.network):
                return "Keine Verbindung zu GitHub. Später erneut versuchen."
            case .failed(.rateLimited):
                return "GitHub begrenzt gerade die Anfragen. Später erneut versuchen."
            case .failed(.unexpectedResponse):
                return "Die Antwort von GitHub war unerwartet."
            case .failed(.unknownCurrentVersion):
                return "Die eigene Version ist unbekannt."
            }
        }
    }

    /// Status menu entry for an available update.
    static func menuTitle(for release: ReleaseInfo) -> String {
        "Update verfügbar: Gesto \(release.version) …"
    }
}
