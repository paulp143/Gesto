import Foundation
import GestoCore
import Observation

/// Logic of the settings pane "Such-Menü" (issue #229). Holds the selection and the editor sheet state
/// and forwards every change to `SettingsModel`. All texts are German, as in the rest of the UI.
@MainActor
@Observable
final class SearchMenuSettingsModel {
    /// One list row. `subtitle` is the URL template of a web search; fixed rows have none.
    struct Row: Identifiable, Equatable {
        let id: String
        let title: String
        let subtitle: String?
        let isEnabled: Bool
        let isFixed: Bool
    }

    /// Settings shown by this model. Its mirror is read for every change.
    private let settings: SettingsModel

    var selectedID: String?
    var isEditorPresented = false
    var editorName = ""
    var editorURL = ""
    var editorError: String?
    /// Id of the web entry being edited; `nil` while adding a new one.
    private(set) var editingID: String?

    init(settings: SettingsModel) {
        self.settings = settings
    }

    // MARK: Texts

    static let addTitle = "Suchmaschine hinzufügen"
    static let editTitle = "Suchmaschine bearbeiten"
    static let urlPlaceholder = "https://example.com/search?q=%s"
    static let resetTitle = "Standard wiederherstellen"
    static let resetMessage = "Eigene Suchmaschinen werden entfernt."
    static let disabledHint = "„Such-Menü öffnen“ ist unter „Gesten“ deaktiviert."
    static let unboundHint = "Dem Such-Menü ist keine Geste zugeordnet. Lege sie unter „Gesten“ fest."
    static let footer = """
        Gesto liest die Markierung über die Bedienungshilfen und nutzt nie die Zwischenablage. \
        Gespeichert werden nur diese Einträge, nie der gesuchte Text. \
        Für Spotlight muss ⌘Leertaste, für Finder ⌥⌘Leertaste in den Systemeinstellungen aktiv sein.
        """

    /// The introduction: the gesture that opens the menu, or why it cannot be used.
    static func intro(gestures: [Gesture], enabled: Bool) -> String {
        guard enabled else { return disabledHint }
        guard !gestures.isEmpty else { return unboundHint }
        let list = gestures.map(\.description).joined(separator: " oder ")
        return "Zeichne \(list), während Text markiert ist, und wähle eine Suche."
    }

    /// The message shown under the editor for a refused input.
    static func message(for error: SearchEngineInputError) -> String {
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

    static let listFullMessage = "Es sind höchstens \(SearchMenuEntry.maximumCount) Einträge möglich."

    // MARK: State

    var rows: [Row] {
        settings.searchMenuEntries.map { entry in
            let subtitle: String?
            if case .web(let engine) = entry.target {
                subtitle = engine.urlTemplate
            } else {
                subtitle = nil
            }
            return Row(id: entry.id, title: entry.title, subtitle: subtitle, isEnabled: entry.isEnabled, isFixed: entry.isFixed)
        }
    }

    var selectedRow: Row? {
        guard let selectedID else { return nil }
        return rows.first { $0.id == selectedID }
    }

    /// Only web entries can be edited or removed.
    var canEdit: Bool { selectedRow.map { !$0.isFixed } ?? false }
    var canRemove: Bool { canEdit }

    var canMoveUp: Bool {
        guard let index = selectedIndex else { return false }
        return index > 0
    }

    var canMoveDown: Bool {
        guard let index = selectedIndex else { return false }
        return index < rows.count - 1
    }

    /// `true` if the menu entries differ from the defaults.
    var isModified: Bool { settings.isModified(.searchMenu) }

    private var selectedIndex: Int? {
        guard let selectedID else { return nil }
        return rows.firstIndex { $0.id == selectedID }
    }

    // MARK: Changes

    func setEnabled(id: String, _ enabled: Bool) {
        settings.setSearchMenuEntry(id: id, enabled: enabled)
    }

    func move(fromOffsets: IndexSet, toOffset: Int) {
        settings.moveSearchMenuEntries(fromOffsets: fromOffsets, toOffset: toOffset)
    }

    func moveSelectedUp() {
        guard let selectedID, canMoveUp else { return }
        settings.moveSearchMenuEntry(id: selectedID, by: -1)
    }

    func moveSelectedDown() {
        guard let selectedID, canMoveDown else { return }
        settings.moveSearchMenuEntry(id: selectedID, by: 1)
    }

    /// Removes the selected web entry. Returns `false` if nothing removable is selected.
    @discardableResult
    func removeSelected() -> Bool {
        guard canRemove, let selectedID else { return false }
        let removed = settings.removeSearchMenuEntry(id: selectedID)
        if removed { self.selectedID = nil }
        return removed
    }

    func beginAdd() {
        editingID = nil
        editorName = ""
        editorURL = ""
        editorError = nil
        isEditorPresented = true
    }

    /// Opens the editor for the selected web entry. Returns `false` if the selection cannot be edited.
    @discardableResult
    func beginEdit() -> Bool {
        guard canEdit, let row = selectedRow, let subtitle = row.subtitle else { return false }
        editingID = row.id
        editorName = row.title
        editorURL = subtitle
        editorError = nil
        isEditorPresented = true
        return true
    }

    /// Saves the editor. Closes it and returns `true` on success; otherwise keeps it open with a message.
    @discardableResult
    func submitEditor() -> Bool {
        let change: SearchEntryChange
        if let editingID {
            change = settings.updateSearchWebEntry(id: editingID, name: editorName, urlTemplate: editorURL)
        } else {
            change = settings.addSearchWebEntry(name: editorName, urlTemplate: editorURL, id: UUID().uuidString)
        }
        switch change {
        case .done:
            isEditorPresented = false
            editorError = nil
            return true
        case .rejected(let error):
            editorError = Self.message(for: error)
        case .listFull:
            editorError = Self.listFullMessage
        case .notFound:
            editorError = "Der Eintrag ist nicht mehr vorhanden."
        }
        return false
    }

    func resetToDefaults() {
        settings.reset(.searchMenu)
        selectedID = nil
    }
}
