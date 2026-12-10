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
    public static let tabTitle = "Such-Menü"
    public static let addTitle = "Suchmaschine hinzufügen"
    public static let editTitle = "Suchmaschine bearbeiten"
    public static let namePlaceholder = "Name"
    public static let urlPlaceholder = "https://example.com/search?q=%s"
    public static let resetTitle = "Standard wiederherstellen"
    public static let resetMessage = "Eigene Suchmaschinen werden entfernt."
    public static let disabledHint = "„Such-Menü öffnen“ ist unter „Gesten“ deaktiviert."
    public static let unboundHint = "Dem Such-Menü ist keine Geste zugeordnet. Lege sie unter „Gesten“ fest."
    public static let notFoundMessage = "Der Eintrag ist nicht mehr vorhanden."
    /// The settings file could not be written; the dialog stays open.
    public static let saveFailedMessage = "Die Einstellungen konnten nicht gespeichert werden."
    /// Spotlight and „Dateien" always take a place, so this many web searches fit into the list.
    public static let maximumWebEngines = SearchMenuEntry.maximumCount - 2
    public static let listFullMessage = "Es sind höchstens \(maximumWebEngines) Suchmaschinen möglich."
    public static let footer = """
        Gesto liest den zuletzt markierten Text (primäre Auswahl von X11) und nutzt nie die Zwischenablage. \
        Ist nichts mehr markiert, kann noch der zuletzt markierte Text erscheinen. \
        Gespeichert werden nur diese Einträge, nie der gesuchte Text. \
        „Dateien“ öffnet ein neues Fenster der Dateiverwaltung und tippt den Text in dessen Suche.
        """

    /// The introduction: the gesture that opens the menu, or why it cannot be used.
    public static func intro(_ settings: GestoSettings, defaults: ActionMap) -> String {
        guard settings.isActionEnabled(.searchMenu) else { return disabledHint }
        let gestures = settings.globalGestures(for: .builtIn(.searchMenu), defaults: defaults)
        guard !gestures.isEmpty else { return unboundHint }
        let list = gestures.map(\.description).joined(separator: " oder ")
        return "Zeichne \(list), während Text markiert ist, und wähle eine Suche."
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
        case .emptyName: "Bitte einen Namen eingeben."
        case .nameTooLong: "Der Name darf höchstens \(SearchWebEngine.maximumNameLength) Zeichen lang sein."
        case .emptyURL: "Bitte eine Adresse eingeben."
        case .urlTooLong: "Die Adresse ist zu lang."
        case .missingPlaceholder: "Die Adresse braucht %s an der Stelle des Suchbegriffs."
        case .invalidURL: "Die Adresse ist ungültig."
        case .unsupportedScheme: "Nur http- und https-Adressen sind erlaubt."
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
