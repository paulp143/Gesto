import GestoCore
import Observation

/// State and German texts of the "Gesperrt" tab (issues #106, #113): blocked apps and websites,
/// each entry with a switch (on = blocked, off = paused but kept), websites also as links.
/// Testable without UI; the pane only lays it out. No timers.
@MainActor
@Observable
final class BlockedSettingsModel {
    /// A hint below a section. `isError` shows it in red.
    struct Message: Equatable {
        let text: String
        let isError: Bool
    }

    /// One row of the app list. `isBlocked == false`: paused, kept in the list.
    struct AppRow: Identifiable, Equatable {
        /// The bundle identifier.
        let id: String
        let app: LauncherApp
        let isBlocked: Bool
    }

    /// One row of the website list. `isBlocked == false`: paused, kept in the list.
    struct SiteRow: Identifiable, Equatable {
        let id: BlockedSite
        /// "example.com" or "youtube.com/watch".
        let title: String
        /// SF Symbol: "globe" for a domain, "link" for a link.
        let symbolName: String
        let isBlocked: Bool
    }

    static let intro = "In gesperrten Apps und auf gesperrten Websites erkennt Gesto keine Gesten. Der Auslöser (standardmäßig Rechtsklick ziehen) geht dort direkt an die App oder die Seite."
    static let appsHeader = "Apps"
    static let emptyAppsText = "Keine gesperrten Apps."
    static let addAppTitle = "App hinzufügen …"
    static let pickerMessage = "App auswählen, in der Gesten aus sein sollen"
    static let appsFooter = "In diesen Apps erreicht das Rechts-Ziehen immer die App selbst. Die Hilfeleiste erscheint dort nicht. Ausgeschaltete Einträge bleiben in der Liste, sperren aber nichts."
    static let ownAppMessage = "Gesto selbst kann nicht gesperrt werden."
    static let sitesHeader = "Websites"
    static let emptySitesText = "Keine gesperrten Websites."
    static let sitesFooter = "Eine Domain sperrt die Website mit allen Subdomains, ein Link nur diese Seite und die Seiten darunter. Gespeichert wird nur, was du hier einträgst; „Aktuelle Seite“ speichert nur den Domain-Namen. Gesto merkt sich nie, welche Seiten du besuchst. Erkannt werden Safari, Chrome und Brave. Ausgeschaltete Einträge bleiben in der Liste, sperren aber nichts."
    static let siteLimitMessage = "Die Liste ist voll. Es sind höchstens \(GestoSettings.maximumBlockedSites) Websites möglich."
    static let noSiteMessage = "Keine Website erkannt. Öffne die Seite in Safari, Chrome oder Brave und versuche es erneut."
    static let statusMenuItemTitle = "Gesten auf dieser Seite deaktivieren"
    static let removeAppTitle = "Ausgewählte App entfernen"
    static let removeSiteTitle = "Ausgewählte Website entfernen"
    static let addSiteTitle = "Website hinzufügen"
    static let enterSiteTitle = "Website eingeben …"
    static let currentSiteTitle = "Aktuelle Seite"
    static let siteSheetTitle = "Website sperren"
    static let siteSheetMessage = "Gib eine Domain wie example.com ein oder füge einen Link ein. Mit Pfad wird nur diese Seite mit den Seiten darunter gesperrt."
    static let siteInputPlaceholder = "example.com oder https://…"
    static let cancelTitle = "Abbrechen"
    static let addTitle = "Hinzufügen"
    static let unsupportedSchemeMessage = "Nur Adressen mit http:// oder https:// sind möglich."
    static let invalidAddressMessage = "Das ist keine gültige Domain oder Adresse."
    static let tooLongMessage = "Der Link ist zu lang."

    static func toggleAccessibilityLabel(_ name: String) -> String { "\(name) sperren" }
    static func domainPreview(_ host: String) -> String { "Domain \(host) mit allen Subdomains" }
    static func linkPreview(_ title: String) -> String { "Link \(title) und die Seiten darunter" }
    static func alreadyBlockedMessage(name: String) -> String { "\(name) ist bereits gesperrt." }
    static func siteAddedMessage(_ host: String) -> String { "Gesten auf \(host) deaktiviert." }
    static func siteAlreadyMessage(_ host: String) -> String { "Gesten auf \(host) sind bereits deaktiviert." }
    static func siteResumedMessage(_ title: String) -> String { "Gesten auf \(title) wieder deaktiviert." }
    static func appResumedMessage(name: String) -> String { "\(name) ist wieder gesperrt." }

    private(set) var appMessage: Message?
    private(set) var siteMessage: Message?

    /// The selected row of each list (the − button removes it). Cleared when its entry is removed.
    var selectedAppID: String?
    var selectedSite: BlockedSite?

    /// The text of the "add website" field, and what is wrong with it after a failed submit.
    var siteInput = "" {
        // An error belongs to the text it was raised for; typing on makes it stale.
        didSet { if siteInputError != nil, siteInput != oldValue { siteInputError = nil } }
    }
    private(set) var siteInputError: String?

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let picker: any ApplicationPicker
    @ObservationIgnored private let currentHost: @MainActor () -> String?
    @ObservationIgnored private let ownBundleIdentifier: String?
    /// Icons of the listed apps. Loaded lazily while the pane renders, never per event.
    @ObservationIgnored private let icons: LauncherIconCache

    init(
        settings: SettingsModel,
        picker: any ApplicationPicker,
        currentHost: @escaping @MainActor () -> String?,
        ownBundleIdentifier: String?,
        icons: LauncherIconCache = LauncherIconCache()
    ) {
        self.settings = settings
        self.picker = picker
        self.currentHost = currentHost
        self.ownBundleIdentifier = ownBundleIdentifier
        self.icons = icons
    }

    /// Listed apps in insertion order, paused ones included.
    var appRows: [AppRow] {
        settings.blockedApps.map { AppRow(id: $0.app.bundleIdentifier, app: $0.app, isBlocked: !$0.isPaused) }
    }

    /// Listed websites, sorted, paused ones included.
    var siteRows: [SiteRow] {
        settings.blockedSites.map {
            SiteRow(
                id: $0.site,
                title: $0.site.displayName,
                symbolName: $0.site.isLink ? "link" : "globe",
                isBlocked: !$0.isPaused
            )
        }
    }

    /// `true` if the selected app is still listed.
    var canRemoveApp: Bool {
        guard let selectedAppID else { return false }
        return appRows.contains { $0.id == selectedAppID }
    }

    /// `true` if the selected website is still listed.
    var canRemoveSite: Bool {
        guard let selectedSite else { return false }
        return siteRows.contains { $0.id == selectedSite }
    }

    func icon(for app: LauncherApp) -> LauncherIcon {
        icons.icon(for: app)
    }

    /// Asks for an app and blocks it.
    func addApp() {
        // Strong capture on purpose, like `AppMenuSettingsModel.chooseApp`: the pick must not get
        // lost if the pane re-renders while the dialog is open. The picker drops the closure when
        // it is done, so no cycle remains.
        picker.pickApplication { result in
            self.handlePick(result)
        }
    }

    /// Switches the listed app on (blocked) or off (paused, kept in the list).
    func setApp(bundleIdentifier: String, blocked: Bool) {
        appMessage = nil
        settings.setAppPaused(bundleIdentifier: bundleIdentifier, paused: !blocked)
    }

    func removeApp(bundleIdentifier: String) {
        appMessage = nil
        settings.enableApp(bundleIdentifier: bundleIdentifier)
        if selectedAppID?.lowercased() == bundleIdentifier.lowercased() { selectedAppID = nil }
    }

    func removeSelectedApp() {
        guard let selectedAppID else { return }
        removeApp(bundleIdentifier: selectedAppID)
    }

    /// Switches the listed website on (blocked) or off (paused, kept in the list).
    func setSite(_ site: BlockedSite, blocked: Bool) {
        siteMessage = nil
        settings.setSitePaused(site, paused: !blocked)
    }

    func removeSite(_ site: BlockedSite) {
        siteMessage = nil
        settings.removeSite(site)
        if selectedSite == site { selectedSite = nil }
    }

    func removeSelectedSite() {
        guard let selectedSite else { return }
        removeSite(selectedSite)
    }

    /// Clears the field before the sheet opens.
    func beginSiteInput() {
        siteInput = ""
        siteInputError = nil
    }

    /// `true` unless the field is empty or only whitespace and invisible characters.
    var canSubmitSiteInput: Bool {
        BlockedSiteInput.parse(siteInput) != .failure(.empty)
    }

    /// What the typed text would block, or `nil` for an empty or invalid text.
    var siteInputPreview: String? {
        guard case .success(let site) = BlockedSiteInput.parse(siteInput) else { return nil }
        return site.isLink ? Self.linkPreview(site.displayName) : Self.domainPreview(site.host)
    }

    /// Adds what the field holds. `true` if the sheet may close: the entry was added, resumed or was
    /// already covered (the section footer says which). `false` (sheet stays open) for an empty field
    /// and, with `siteInputError` set, for an invalid one.
    @discardableResult
    func submitSiteInput() -> Bool {
        switch BlockedSiteInput.parse(siteInput) {
        case .failure(.empty):
            return false
        case .failure(let error):
            siteInputError = Self.message(for: error)
            return false
        case .success(let site):
            siteMessage = Self.siteMessage(for: settings.addSite(site))
            siteInput = ""
            siteInputError = nil
            return true
        }
    }

    /// Reads the page of the last app other than Gesto once and blocks its host.
    func disableCurrentSite() {
        siteMessage = Self.siteMessage(for: settings.disableCurrentSite(host: currentHost()))
    }

    static func siteMessage(for outcome: SiteAddOutcome) -> Message {
        switch outcome {
        case .added(let site): Message(text: siteAddedMessage(site.displayName), isError: false)
        case .alreadyCovered(let site): Message(text: siteAlreadyMessage(site.displayName), isError: false)
        case .resumed(let site): Message(text: siteResumedMessage(site.displayName), isError: false)
        case .limitReached: Message(text: siteLimitMessage, isError: true)
        }
    }

    static func message(for error: BlockedSiteInputError) -> String {
        switch error {
        case .empty, .invalidAddress: invalidAddressMessage
        case .unsupportedScheme: unsupportedSchemeMessage
        case .tooLong: tooLongMessage
        }
    }

    static func siteMessage(for outcome: SiteDisableOutcome) -> Message {
        switch outcome {
        case .added(let host): Message(text: siteAddedMessage(host), isError: false)
        case .alreadyCovered(let host): Message(text: siteAlreadyMessage(host), isError: false)
        case .resumed(let host): Message(text: siteResumedMessage(host), isError: false)
        case .unreadable: Message(text: noSiteMessage, isError: true)
        case .limitReached: Message(text: siteLimitMessage, isError: true)
        }
    }

    /// HUD text for the status menu item.
    static func hudText(for outcome: SiteDisableOutcome) -> String {
        switch outcome {
        case .added(let host): "Gesten auf \(host) deaktiviert"
        case .alreadyCovered(let host): "Gesten auf \(host) bereits deaktiviert"
        case .resumed(let host): "Gesten auf \(host) wieder deaktiviert"
        case .unreadable: "Keine Website erkannt"
        case .limitReached: "Liste der gesperrten Websites ist voll"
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
