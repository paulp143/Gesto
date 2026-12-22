import GestoCore

/// One row of the "Websites" tab (issue #336). `isBlocked == false`: paused, kept in the list.
public struct SitesPaneRow: Equatable, Sendable {
    public let site: BlockedSite
    /// "example.com" or "example.org/news".
    public let title: String
    /// What the entry covers: a domain or a link.
    public let detail: String
    public let isBlocked: Bool
}

/// What adding the typed text did.
public enum SitesPaneAddResult: Equatable, Sendable {
    /// The list holds the site now; the message says how.
    case done(String)
    /// Nothing was changed; the message says why and the dialog stays open.
    case rejected(String)
}

/// Texts, rows and list changes of the "Websites" tab of the Linux settings window (issue #336). Pure, so the
/// tab is tested without GTK. The rules are those of GestoCore (`addSite`, `setSitePaused`, `removeSite`).
/// Only websites: blocked apps are not applied under Linux. The messages speak about the list only, never
/// about gestures being off, because that is true only while the detection is switched on.
public enum SitesPaneModel {
    /// The one place that shows or hides the tab. It is shown since the page in front is read and gestures are
    /// really switched off on the listed websites (issue #336).
    public static let isTabVisible = true

    // MARK: The switch

    public static var switchTitle: String {
        Localization.text(de: "Gesten auf diesen Websites abschalten", en: "Turn gestures off on these websites")
    }
    public static var switchHint: String {
        Localization.text(
            de: "Gesto liest dazu die Adresse der Seite im Browser, nur Host und Pfad und nur, solange ein Chromium-Browser vorn ist. Nichts wird gespeichert.",
            en: "To do this, Gesto reads the address of the page in the browser, host and path only, and only while a Chromium browser is in front. Nothing is stored."
        )
    }
    public static var browsersNote: String {
        Localization.text(
            de: "Erkannt werden Chromium-Browser: Brave, Chrome, Chromium, Edge, Vivaldi und Opera. Getestet ist nur Brave, die anderen sind nicht getestet.",
            en: "Chromium browsers are detected: Brave, Chrome, Chromium, Edge, Vivaldi and Opera. Only Brave is tested; the others are not tested."
        )
    }
    public static var emptyListHint: String {
        Localization.text(
            de: "Die Erkennung läuft erst, wenn eine Website in der Liste steht.",
            en: "Detection runs only once a website is in the list."
        )
    }
    public static var restartBrowserMessage: String {
        Localization.text(
            de: "Starte deinen Browser neu, damit die Erkennung wirkt.",
            en: "Restart your browser so that the detection takes effect."
        )
    }
    public static var confirmationTitle: String {
        Localization.text(de: "Bedienungshilfen einschalten?", en: "Turn on accessibility?")
    }
    public static var confirmationMessage: String {
        Localization.text(
            de: "Gesto braucht dafür die Bedienungshilfen des Desktops. Sie werden für alle Apps deines Kontos eingeschaltet, nicht nur für Gesto, und können mehr Speicher und Rechenzeit kosten. Danach musst du den Browser neu starten. Wenn du die Website-Sperre ausschaltest, schaltet Gesto sie wieder aus.",
            en: "Gesto needs the accessibility services of the desktop for this. They are turned on for all apps of your account, not only for Gesto, and can use more memory and processing time. You have to restart the browser afterwards. When you turn the website blocking off, Gesto turns them off again."
        )
    }
    public static var confirmationAction: String {
        Localization.text(de: "Einschalten", en: "Turn On")
    }
    public static var accessibilityUnavailableMessage: String {
        Localization.text(
            de: "Die Bedienungshilfen sind nicht erreichbar. Die Website-Sperre bleibt aus.",
            en: "The accessibility services cannot be reached. Website blocking stays off."
        )
    }
    public static var enableFailedMessage: String {
        Localization.text(
            de: "Die Bedienungshilfen ließen sich nicht einschalten. Die Website-Sperre bleibt aus.",
            en: "The accessibility services could not be turned on. Website blocking stays off."
        )
    }
    /// Shown once when the tab opens with the switch on while the accessibility services are off (they were turned
    /// off by someone else, or by a restart of the session); nothing is changed by itself.
    public static var servicesOffMessage: String {
        Localization.text(
            de: "Die Bedienungshilfen sind aus, obwohl die Website-Sperre eingeschaltet ist. Schalte die Sperre aus und wieder ein, dann fragt Gesto erneut.",
            en: "The accessibility services are off although website blocking is on. Turn blocking off and on again, and Gesto asks again."
        )
    }
    public static var resetFailedMessage: String {
        Localization.text(
            de: "Die Bedienungshilfen ließen sich nicht wieder ausschalten. Gesto versucht es beim nächsten Ausschalten noch einmal.",
            en: "The accessibility services could not be turned off again. Gesto tries again the next time you turn this off."
        )
    }

    public static var tabTitle: String { Localization.text(de: "Websites", en: "Websites") }
    public static var intro: String {
        Localization.text(
            de: "Auf gesperrten Websites erkennt Gesto keine Gesten. Der Auslöser geht dort direkt an die Seite.",
            en: "On blocked websites, Gesto recognizes no gestures. The trigger goes straight to the page there."
        )
    }
    public static var emptyText: String { Localization.text(de: "Keine gesperrten Websites.", en: "No blocked websites.") }
    public static var footer: String {
        Localization.text(
            de: "Eine Domain sperrt die Website mit allen Subdomains, ein Link nur diese Seite und die Seiten darunter. Gespeichert wird nur, was du hier einträgst. Gesto merkt sich nie, welche Seiten du besuchst. Ausgeschaltete Einträge bleiben in der Liste, sperren aber nichts.",
            en: "A domain blocks the website with all its subdomains; a link blocks only that page and the pages below it. Only what you enter here is stored. Gesto never remembers which pages you visit. Entries that are turned off stay in the list but block nothing."
        )
    }
    public static var addTitle: String { Localization.text(de: "Website hinzufügen", en: "Add Website") }
    public static var dialogTitle: String { Localization.text(de: "Website sperren", en: "Block Website") }
    public static var dialogMessage: String {
        Localization.text(
            de: "Gib eine Domain wie example.com ein oder füge einen Link ein. Mit Pfad wird nur diese Seite mit den Seiten darunter gesperrt.",
            en: "Enter a domain such as example.com or paste a link. With a path, only that page and the pages below it are blocked."
        )
    }
    public static var inputPlaceholder: String {
        Localization.text(de: "example.com oder https://…", en: "example.com or https://…")
    }
    public static var domainDetail: String {
        Localization.text(de: "Domain mit allen Subdomains", en: "Domain with all subdomains")
    }
    public static var linkDetail: String {
        Localization.text(de: "Link und die Seiten darunter", en: "Link and the pages below it")
    }
    public static var invalidAddressMessage: String {
        Localization.text(de: "Das ist keine gültige Domain oder Adresse.", en: "This is not a valid domain or address.")
    }
    public static var unsupportedSchemeMessage: String {
        Localization.text(
            de: "Nur Adressen mit http:// oder https:// sind möglich.",
            en: "Only addresses with http:// or https:// are possible."
        )
    }
    public static var tooLongMessage: String { Localization.text(de: "Der Link ist zu lang.", en: "The link is too long.") }
    public static var limitMessage: String {
        Localization.text(
            de: "Die Liste ist voll. Es sind höchstens \(GestoSettings.maximumBlockedSites) Websites möglich.",
            en: "The list is full. At most \(GestoSettings.maximumBlockedSites) websites are possible."
        )
    }
    /// The settings file could not be written; the dialog stays open.
    public static var saveFailedMessage: String {
        Localization.text(
            de: "Die Einstellungen konnten nicht gespeichert werden.",
            en: "The settings could not be saved."
        )
    }

    public static func addedMessage(_ title: String) -> String {
        Localization.text(de: "\(title) wurde hinzugefügt.", en: "\(title) was added.")
    }
    public static func coveredMessage(_ title: String) -> String {
        Localization.text(de: "\(title) ist bereits gesperrt.", en: "\(title) is already blocked.")
    }
    public static func resumedMessage(_ title: String) -> String {
        Localization.text(de: "\(title) ist wieder eingeschaltet.", en: "\(title) is turned on again.")
    }
    public static func blockAccessibilityLabel(_ title: String) -> String {
        Localization.text(de: "\(title) sperren", en: "Block \(title)")
    }

    /// The listed websites in the order of the settings (sorted), paused ones included.
    public static func rows(_ settings: GestoSettings) -> [SitesPaneRow] {
        settings.blockedSites.map {
            SitesPaneRow(
                site: $0.site,
                title: $0.site.displayName,
                detail: $0.site.isLink ? linkDetail : domainDetail,
                isBlocked: !$0.isPaused
            )
        }
    }

    /// Adds what the user typed or pasted (`BlockedSiteInput`).
    public static func add(_ input: String, to settings: inout GestoSettings) -> SitesPaneAddResult {
        switch BlockedSiteInput.parse(input) {
        case .failure(.empty), .failure(.invalidAddress):
            return .rejected(invalidAddressMessage)
        case .failure(.unsupportedScheme):
            return .rejected(unsupportedSchemeMessage)
        case .failure(.tooLong):
            return .rejected(tooLongMessage)
        case .success(let site):
            switch settings.addSite(site) {
            case .added(let added): return .done(addedMessage(added.displayName))
            case .alreadyCovered(let covered): return .done(coveredMessage(covered.displayName))
            case .resumed(let resumed): return .done(resumedMessage(resumed.displayName))
            case .limitReached: return .rejected(limitMessage)
            }
        }
    }

    /// Switches the listed website on (blocked) or off (paused, kept in the list).
    public static func setBlocked(_ settings: inout GestoSettings, site: BlockedSite, _ blocked: Bool) {
        settings.setSitePaused(site, !blocked)
    }

    public static func remove(_ settings: inout GestoSettings, site: BlockedSite) {
        settings.removeSite(site)
    }
}
