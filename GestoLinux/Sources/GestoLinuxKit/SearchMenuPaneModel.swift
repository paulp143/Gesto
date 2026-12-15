import GestoCore

/// One visible row of the "Such-Menü" tab (issue #230). `subtitle` is the URL template of a web search;
/// the fixed „Dateien" row has none.
public struct SearchMenuPaneRow: Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let isEnabled: Bool
    public let isFixed: Bool
    public let canMoveUp: Bool
    public let canMoveDown: Bool
}

/// Texts, rows and list changes of the "Such-Menü" tab of the Linux settings window (issue #230). Pure, so the
/// tab is tested without GTK. The error, intro and change texts equal the macOS pane's
/// `SearchMenuSettingsModel` literally; Linux hides Spotlight and shows the Finder entry as „Dateien".
public enum SearchMenuPaneModel {
    public static var tabTitle: String { Localization.text(de: Localization.text(de: "Such-Menü", en: "Search Menu"), en: "Search Menu") }
    public static var addTitle: String { Localization.text(de: Localization.text(de: "Suchmaschine hinzufügen", en: "Add Search Engine"), en: "Add Search Engine") }
    public static var editTitle: String { Localization.text(de: Localization.text(de: "Suchmaschine bearbeiten", en: "Edit Search Engine"), en: "Edit Search Engine") }
    public static let namePlaceholder = "Name"
    public static let urlPlaceholder = "https://example.com/search?q=%s"
    public static var resetTitle: String { Localization.text(de: Localization.text(de: "Standard wiederherstellen", en: "Restore Default"), en: "Restore Default") }
    public static var resetMessage: String {
        Localization.text(
            de: Localization.text(de: "Eigene Suchmaschinen werden entfernt.", en: "Custom search engines will be removed."),
            en: "Custom search engines will be removed."
        )
    }
    public static var disabledHint: String {
        Localization.text(
            de: Localization.text(de: "„Such-Menü öffnen“ ist unter „Gesten“ deaktiviert.", en: "“Open Search Menu” is disabled under “Gestures”."),
            en: "“Open Search Menu” is disabled under “Gestures”."
        )
    }
    public static var unboundHint: String {
        Localization.text(
            de: Localization.text(de: "Dem Such-Menü ist keine Geste zugeordnet. Lege sie unter „Gesten“ fest.", en: "No gesture is assigned to the search menu. Set one under “Gestures”."),
            en: "No gesture is assigned to the search menu. Set one under “Gestures”."
        )
    }
    public static var notFoundMessage: String {
        Localization.text(
            de: Localization.text(de: "Der Eintrag ist nicht mehr vorhanden.", en: "The entry no longer exists."),
            en: "The entry no longer exists."
        )
    }
    /// The settings file could not be written; the dialog stays open.
    public static var saveFailedMessage: String {
        Localization.text(
            de: "Die Einstellungen konnten nicht gespeichert werden.",
            en: "The settings could not be saved."
        )
    }
    /// Spotlight and „Dateien" always take a place, so this many web searches fit into the list.
    public static let maximumWebEngines = SearchMenuEntry.maximumCount - 2
    public static var listFullMessage: String {
        Localization.text(
            de: "Es sind höchstens \(maximumWebEngines) Suchmaschinen möglich.",
            en: "At most \(maximumWebEngines) search engines are possible."
        )
    }
    public static var footer: String {
        Localization.text(
            de: """
                Gesto liest den zuletzt markierten Text (primäre Auswahl von X11) und nutzt nie die Zwischenablage. \
                Ist nichts mehr markiert, kann noch der zuletzt markierte Text erscheinen. \
                Gespeichert werden nur diese Einträge, nie der gesuchte Text. \
                „Dateien“ öffnet ein neues Fenster der Dateiverwaltung und tippt den Text in dessen Suche.
                """,
            en: """
                Gesto reads the most recently selected text (the X11 primary selection) and never uses the clipboard. \
                If nothing is selected any more, the previously selected text may still appear. \
                Only these entries are stored, never the searched text. \
                “Files” opens a new file manager window and types the text into its search.
                """
        )
    }

    /// The introduction: the gesture that opens the menu, or why it cannot be used.
    public static func intro(_ settings: GestoSettings, defaults: ActionMap) -> String {
        guard settings.isActionEnabled(.searchMenu) else { return disabledHint }
        let gestures = settings.globalGestures(for: .builtIn(.searchMenu), defaults: defaults)
        guard !gestures.isEmpty else { return unboundHint }
        let list = gestures.map(\.description).joined(separator: Localization.text(de: Localization.text(de: " oder ", en: " or "), en: " or "))
        return Localization.text(de: Localization.text(de: "Zeichne \(list), während Text markiert ist, und wähle eine Suche.", en: "Draw \(list) while text is selected, and choose a search."), en: "Draw \(list) while text is selected, and choose a search.")
    }

    /// The visible rows in list order: Spotlight is left out, the Finder entry reads „Dateien".
    public static func rows(_ settings: GestoSettings) -> [SearchMenuPaneRow] {
        let visible = settings.searchMenuEntries.filter(LinuxSearchMenu.isAvailable)
        return visible.enumerated().map { index, entry in
            let subtitle: String?
            if case .web(let engine) = entry.target {
                subtitle = engine.urlTemplate
            } else {
                subtitle = nil
            }
            return SearchMenuPaneRow(
                id: entry.id,
                title: LinuxSearchMenu.title(for: entry),
                subtitle: subtitle,
                isEnabled: entry.isEnabled,
                isFixed: entry.isFixed,
                canMoveUp: index > 0,
                canMoveDown: index < visible.count - 1
            )
        }
    }

    /// `false` once the list holds as many entries as the core allows (Spotlight included).
    public static func canAdd(_ settings: GestoSettings) -> Bool {
        settings.searchMenuEntries.count < SearchMenuEntry.maximumCount
    }

    /// Moves the entry `id` by `offset` places in the visible list (Spotlight is hidden, so it is jumped over).
    /// Clamped to the visible list; unknown or hidden ids change nothing.
    public static func move(_ settings: inout GestoSettings, id: String, by offset: Int) {
        let entries = settings.searchMenuEntries
        let visibleIndices = entries.indices.filter { LinuxSearchMenu.isAvailable(entries[$0]) }
        guard let position = visibleIndices.firstIndex(where: { entries[$0].id == id }) else { return }
        let targetPosition = min(max(position + offset, 0), visibleIndices.count - 1)
        guard targetPosition != position else { return }
        settings.moveSearchMenuEntry(id: id, by: visibleIndices[targetPosition] - visibleIndices[position])
    }

    /// The message shown under the editor for a refused input.
    public static func message(for error: SearchEngineInputError) -> String {
        switch error {
        case .emptyName: Localization.text(de: Localization.text(de: "Bitte einen Namen eingeben.", en: "Please enter a name."), en: "Please enter a name.")
        case .nameTooLong: Localization.text(de: Localization.text(de: "Der Name darf höchstens \(SearchWebEngine.maximumNameLength) Zeichen lang sein.", en: "The name can be at most \(SearchWebEngine.maximumNameLength) characters long."), en: "The name can be at most \(SearchWebEngine.maximumNameLength) characters long.")
        case .emptyURL: Localization.text(de: Localization.text(de: "Bitte eine Adresse eingeben.", en: "Please enter an address."), en: "Please enter an address.")
        case .urlTooLong: Localization.text(de: Localization.text(de: "Die Adresse ist zu lang.", en: "The address is too long."), en: "The address is too long.")
        case .missingPlaceholder: Localization.text(de: Localization.text(de: "Die Adresse braucht %s an der Stelle des Suchbegriffs.", en: "The address needs %s where the search term goes."), en: "The address needs %s where the search term goes.")
        case .invalidURL: Localization.text(de: Localization.text(de: "Die Adresse ist ungültig.", en: "The address is invalid."), en: "The address is invalid.")
        case .unsupportedScheme: Localization.text(de: Localization.text(de: "Nur http- und https-Adressen sind erlaubt.", en: "Only http and https addresses are allowed."), en: "Only http and https addresses are allowed.")
        }
    }

    /// The message shown under the editor for a change that did not happen; `nil` for `.done`.
    public static func message(for change: SearchEntryChange) -> String? {
        switch change {
        case .done: nil
        case .rejected(let error): message(for: error)
        case .listFull: listFullMessage
        case .notFound: notFoundMessage
        }
    }

    /// `true` if the menu entries differ from the defaults.
    public static func isModified(_ settings: GestoSettings) -> Bool {
        ResettableSetting.searchMenu.isModified(in: settings)
    }
}
