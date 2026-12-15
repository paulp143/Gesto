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

    static var intro: String {
        Localization.text(
            de: "In gesperrten Apps und auf gesperrten Websites erkennt Gesto keine Gesten. Der Auslöser geht dort direkt an die App oder die Seite.",
            en: "In blocked apps and on blocked websites, Gesto recognizes no gestures. The trigger goes straight to the app or the page there."
        )
    }
    static let appsHeader = "Apps"
    static var emptyAppsText: String { Localization.text(de: "Keine gesperrten Apps.", en: "No blocked apps.") }
    static var addAppTitle: String { Localization.text(de: "App hinzufügen …", en: "Add App …") }
    static var pickerMessage: String {
        Localization.text(
            de: "App auswählen, in der Gesten aus sein sollen",
            en: "Choose an app in which gestures should be off"
        )
    }
    static var appsFooter: String {
        Localization.text(
            de: "In diesen Apps erreicht der Auslöser immer die App selbst. Die Hilfeleiste erscheint dort nicht. Ausgeschaltete Einträge bleiben in der Liste, sperren aber nichts.",
            en: "In these apps the trigger always reaches the app itself. The help bar does not appear there. Entries that are turned off stay in the list but block nothing."
        )
    }
    static var ownAppMessage: String {
        Localization.text(
            de: "Gesto selbst kann nicht gesperrt werden.",
            en: "Gesto itself cannot be blocked."
        )
    }
    static let sitesHeader = "Websites"
    static var emptySitesText: String {
        Localization.text(
            de: "Keine gesperrten Websites.",
            en: "No blocked websites."
        )
    }
    static var sitesFooter: String {
        Localization.text(
            de: "Eine Domain sperrt die Website mit allen Subdomains, ein Link nur diese Seite und die Seiten darunter. Gespeichert wird nur, was du hier einträgst; „Aktuelle Seite“ speichert nur den Domain-Namen. Gesto merkt sich nie, welche Seiten du besuchst. Erkannt werden Safari, Chrome und Brave. Ausgeschaltete Einträge bleiben in der Liste, sperren aber nichts.",
            en: "A domain blocks the website with all its subdomains; a link blocks only that page and the pages below it. Only what you enter here is stored; “Current Page” stores only the domain name. Gesto never remembers which pages you visit. Safari, Chrome and Brave are detected. Entries that are turned off stay in the list but block nothing."
        )
    }
    static var siteLimitMessage: String {
        Localization.text(
            de: "Die Liste ist voll. Es sind höchstens \(GestoSettings.maximumBlockedSites) Websites möglich.",
            en: "The list is full. At most \(GestoSettings.maximumBlockedSites) websites are possible."
        )
    }
    static var noSiteMessage: String {
        Localization.text(
            de: "Keine Website erkannt. Öffne die Seite in Safari, Chrome oder Brave und versuche es erneut.",
            en: "No website detected. Open the page in Safari, Chrome or Brave and try again."
        )
    }
    static var statusMenuItemTitle: String {
        Localization.text(
            de: "Gesten auf dieser Seite deaktivieren",
            en: "Disable Gestures on This Page"
        )
    }
    static var removeAppTitle: String { Localization.text(de: "Ausgewählte App entfernen", en: "Remove selected app") }
    static var removeSiteTitle: String {
        Localization.text(
            de: "Ausgewählte Website entfernen",
            en: "Remove selected website"
        )
    }
    static var addSiteTitle: String { Localization.text(de: "Website hinzufügen", en: "Add Website") }
    static var enterSiteTitle: String { Localization.text(de: "Website eingeben …", en: "Enter Website …") }
    static var currentSiteTitle: String { Localization.text(de: "Aktuelle Seite", en: "Current Page") }
    static var siteSheetTitle: String { Localization.text(de: "Website sperren", en: "Block Website") }
    static var siteSheetMessage: String {
        Localization.text(
            de: "Gib eine Domain wie example.com ein oder füge einen Link ein. Mit Pfad wird nur diese Seite mit den Seiten darunter gesperrt.",
            en: "Enter a domain such as example.com or paste a link. With a path, only that page and the pages below it are blocked."
        )
    }
    static var siteInputPlaceholder: String {
        Localization.text(
            de: "example.com oder https://…",
            en: "example.com or https://…"
        )
    }
    static var cancelTitle: String { Localization.text(de: "Abbrechen", en: "Cancel") }
    static var addTitle: String { Localization.text(de: "Hinzufügen", en: "Add") }
    static var unsupportedSchemeMessage: String {
        Localization.text(
            de: "Nur Adressen mit http:// oder https:// sind möglich.",
            en: "Only addresses with http:// or https:// are possible."
        )
    }
    static var invalidAddressMessage: String {
        Localization.text(
            de: "Das ist keine gültige Domain oder Adresse.",
            en: "This is not a valid domain or address."
        )
    }
    static var tooLongMessage: String { Localization.text(de: "Der Link ist zu lang.", en: "The link is too long.") }

    static func toggleAccessibilityLabel(_ name: String) -> String { Localization.text(de: "\(name) sperren", en: "Block \(name)") }
    static func domainPreview(_ host: String) -> String { Localization.text(de: "Domain \(host) mit allen Subdomains", en: "Domain \(host) with all subdomains") }
    static func linkPreview(_ title: String) -> String { Localization.text(de: "Link \(title) und die Seiten darunter", en: "Link \(title) and the pages below it") }
    static func alreadyBlockedMessage(name: String) -> String { Localization.text(de: "\(name) ist bereits gesperrt.", en: "\(name) is already blocked.") }
    static func siteAddedMessage(_ host: String) -> String { Localization.text(de: "Gesten auf \(host) deaktiviert.", en: "Gestures disabled on \(host).") }
    static func siteAlreadyMessage(_ host: String) -> String { Localization.text(de: "Gesten auf \(host) sind bereits deaktiviert.", en: "Gestures are already disabled on \(host).") }
    static func siteResumedMessage(_ title: String) -> String { Localization.text(de: "Gesten auf \(title) wieder deaktiviert.", en: "Gestures disabled on \(title) again.") }
    static func appResumedMessage(name: String) -> String { Localization.text(de: "\(name) ist wieder gesperrt.", en: "\(name) is blocked again.") }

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
        case .added(let host): Localization.text(de: "Gesten auf \(host) deaktiviert", en: "Gestures disabled on \(host)")
        case .alreadyCovered(let host): Localization.text(de: "Gesten auf \(host) bereits deaktiviert", en: "Gestures already disabled on \(host)")
        case .resumed(let host): Localization.text(de: "Gesten auf \(host) wieder deaktiviert", en: "Gestures disabled on \(host) again")
        case .unreadable: Localization.text(de: "Keine Website erkannt", en: "No website detected")
        case .limitReached: Localization.text(de: "Liste der gesperrten Websites ist voll", en: "The list of blocked websites is full")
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
