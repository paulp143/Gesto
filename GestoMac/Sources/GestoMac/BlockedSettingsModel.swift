import GestoCore
import Observation

/// State and German texts of the "Gesperrt" tab (issues #106, #113): blocked apps and websites.
/// Testable without UI; the pane only lays it out. No timers.
@MainActor
@Observable
final class BlockedSettingsModel {
    /// A hint below a section. `isError` shows it in red.
    struct Message: Equatable {
        let text: String
        let isError: Bool
    }

    static let intro = "In gesperrten Apps und auf gesperrten Websites erkennt Gesto keine Gesten. Rechtsklick und Rechts-Ziehen gehen dort direkt an die App oder die Seite."
    static let appsHeader = "Apps"
    static let emptyAppsText = "Keine gesperrten Apps."
    static let addAppTitle = "App hinzufügen …"
    static let removeTitle = "Entfernen"
    static let pickerMessage = "App auswählen, in der Gesten aus sein sollen"
    static let appsFooter = "In diesen Apps erreicht das Rechts-Ziehen immer die App selbst. Die Hilfeleiste erscheint dort nicht."
    static let ownAppMessage = "Gesto selbst kann nicht gesperrt werden."
    static let sitesHeader = "Websites"
    static let emptySitesText = "Keine gesperrten Websites."
    static let disableCurrentSiteTitle = "Aktuelle Seite deaktivieren"
    static let sitesFooter = "Auf diesen Websites und ihren Subdomains erreicht das Rechts-Ziehen die Seite. Gespeichert wird nur der Domain-Name, nie die Adresse der Seite. Erkannt werden Safari, Chrome und Brave."
    static let noSiteMessage = "Keine Website erkannt. Öffne die Seite in Safari, Chrome oder Brave und versuche es erneut."
    static let statusMenuItemTitle = "Gesten auf dieser Seite deaktivieren"

    static func removeAccessibilityLabel(_ name: String) -> String { "\(name) entfernen" }
    static func alreadyBlockedMessage(name: String) -> String { "\(name) ist bereits gesperrt." }
    static func siteAddedMessage(_ host: String) -> String { "Gesten auf \(host) deaktiviert." }
    static func siteAlreadyMessage(_ host: String) -> String { "Gesten auf \(host) sind bereits deaktiviert." }
    static func siteResumedMessage(_ title: String) -> String { "Gesten auf \(title) wieder deaktiviert." }
    static func appResumedMessage(name: String) -> String { "\(name) ist wieder gesperrt." }

    private(set) var appMessage: Message?
    private(set) var siteMessage: Message?

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let picker: any ApplicationPicker
    @ObservationIgnored private let currentHost: @MainActor () -> String?
    @ObservationIgnored private let ownBundleIdentifier: String?

    init(
        settings: SettingsModel,
        picker: any ApplicationPicker,
        currentHost: @escaping @MainActor () -> String?,
        ownBundleIdentifier: String?
    ) {
        self.settings = settings
        self.picker = picker
        self.currentHost = currentHost
        self.ownBundleIdentifier = ownBundleIdentifier
    }

    /// Blocked apps in insertion order.
    var apps: [LauncherApp] { settings.disabledApps }
    /// Blocked hosts, sorted.
    var sites: [String] { settings.disabledSites.sorted() }

    /// Asks for an app and blocks it.
    func addApp() {
        // Strong capture on purpose, like `AppMenuSettingsModel.chooseApp`: the pick must not get
        // lost if the pane re-renders while the dialog is open. The picker drops the closure when
        // it is done, so no cycle remains.
        picker.pickApplication { result in
            self.handlePick(result)
        }
    }

    func removeApp(bundleIdentifier: String) {
        appMessage = nil
        settings.enableApp(bundleIdentifier: bundleIdentifier)
    }

    func removeSite(_ host: String) {
        siteMessage = nil
        settings.enableSite(host)
    }

    /// Reads the page of the last app other than Gesto once and blocks its host.
    func disableCurrentSite() {
        siteMessage = Self.siteMessage(for: settings.disableCurrentSite(host: currentHost()))
    }

    static func siteMessage(for outcome: SiteDisableOutcome) -> Message {
        switch outcome {
        case .added(let host): Message(text: siteAddedMessage(host), isError: false)
        case .alreadyCovered(let host): Message(text: siteAlreadyMessage(host), isError: false)
        case .resumed(let host): Message(text: siteResumedMessage(host), isError: false)
        case .unreadable: Message(text: noSiteMessage, isError: true)
        }
    }

    /// HUD text for the status menu item.
    static func hudText(for outcome: SiteDisableOutcome) -> String {
        switch outcome {
        case .added(let host): "Gesten auf \(host) deaktiviert"
        case .alreadyCovered(let host): "Gesten auf \(host) bereits deaktiviert"
        case .resumed(let host): "Gesten auf \(host) wieder deaktiviert"
        case .unreadable: "Keine Website erkannt"
        }
    }

    private func handlePick(_ result: ApplicationPickResult) {
        switch result {
        case .cancelled:
            return
        case .invalid:
            appMessage = Message(text: AppMenuSettingsModel.invalidAppMessage, isError: true)
        case .picked(let app):
            switch settings.disableApp(app, reservedBundleIdentifiers: ownBundleIdentifier.map { [$0] } ?? []) {
            case .added: appMessage = nil
            case .alreadyDisabled: appMessage = Message(text: Self.alreadyBlockedMessage(name: app.name), isError: false)
            case .resumed: appMessage = Message(text: Self.appResumedMessage(name: app.name), isError: false)
            case .reserved: appMessage = Message(text: Self.ownAppMessage, isError: true)
            }
        }
    }
}
