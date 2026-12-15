#if os(Linux)
import CGestoGtk
import Foundation
import GestoCore
import GestoLinuxKit

/// The "Such-Menü" tab (issue #230): the web searches and the fixed „Dateien" entry as one list with a switch
/// per row and buttons to move, edit and remove, below it a button to add a search, and one to go back to the
/// defaults. Layout only: the rows, texts and list changes come from `SearchMenuPaneModel`, the writes go
/// through `SettingsController` (read-modify-write under the file lock).
final class SearchMenuPane {
    let root: Widget
    /// The window the dialogs sit on; set once the window exists.
    var parentWindow: Widget?

    private let controller: SettingsController
    private let intro: Widget
    private let list: Widget
    private let addButton: Widget
    private let resetButton: Widget
    private var rows: [SearchMenuPaneRow] = []
    private var switches: [String: Widget] = [:]
    /// Set while a switch is updated from the settings, so its signal does not write the value back.
    private var isApplying = false
    private var isRebuildScheduled = false

    init(controller: SettingsController) {
        self.controller = controller
        root = gesto_box_new(1, 8)
        gesto_widget_set_margins(root, 16)
        gesto_box_append(root, heading(SearchMenuPaneModel.tabTitle))
        intro = hint("")
        gesto_box_append(root, intro)
        list = gesto_box_new(1, 6)
        gesto_box_append(root, gesto_scrolled_new(list))
        addButton = gesto_button_new("\(SearchMenuPaneModel.addTitle)…")
        gesto_box_append(root, addButton)
        gesto_box_append(root, hint(SearchMenuPaneModel.footer))
        resetButton = gesto_button_new(SearchMenuPaneModel.resetTitle)
        gesto_box_append(root, resetButton)

        onClicked(addButton) { [unowned self] in self.addEngine() }
        onClicked(resetButton) { [unowned self] in self.confirmReset() }
        rebuild()
        controller.onChange { [unowned self] settings in self.settingsChanged(settings) }
    }

    // MARK: Updating

    /// The settings changed, here or elsewhere. A switch that only flipped is updated in place; any other
    /// change of the rows rebuilds the list on the next main loop pass (never inside the signal of a row
    /// that is about to disappear).
    private func settingsChanged(_ settings: GestoSettings) {
        updateChrome(settings)
        let next = SearchMenuPaneModel.rows(settings)
        guard next != rows else { return }
        if Self.sameStructure(next, rows) {
            rows = next
            isApplying = true
            for row in next {
                if let toggle = switches[row.id] { gesto_switch_set_active(toggle, row.isEnabled ? 1 : 0) }
            }
            isApplying = false
        } else if !isRebuildScheduled {
            isRebuildScheduled = true
            afterCurrentEvent { [unowned self] in self.rebuild() }
        }
    }

    /// Same rows apart from the on/off state.
    private static func sameStructure(_ a: [SearchMenuPaneRow], _ b: [SearchMenuPaneRow]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy {
            $0.id == $1.id && $0.title == $1.title && $0.subtitle == $1.subtitle
                && $0.canMoveUp == $1.canMoveUp && $0.canMoveDown == $1.canMoveDown
        }
    }

    /// The parts outside the list: the introduction and the state of the two buttons.
    private func updateChrome(_ settings: GestoSettings) {
        gesto_label_set_text(intro, SearchMenuPaneModel.intro(settings, defaults: LinuxActionMap.defaults))
        gesto_widget_set_sensitive(addButton, SearchMenuPaneModel.canAdd(settings) ? 1 : 0)
        gesto_widget_set_sensitive(resetButton, SearchMenuPaneModel.isModified(settings) ? 1 : 0)
    }

    private func rebuild() {
        isRebuildScheduled = false
        let settings = controller.settings
        updateChrome(settings)
        rows = SearchMenuPaneModel.rows(settings)
        gesto_box_remove_all(list)
        switches = [:]
        for row in rows {
            gesto_box_append(list, makeRow(row))
        }
    }

    private func makeRow(_ row: SearchMenuPaneRow) -> Widget {
        let box = gesto_box_new(0, 8)!
        let toggle = gesto_switch_new()!
        gesto_switch_set_active(toggle, row.isEnabled ? 1 : 0)
        onSwitchChanged(toggle) { [unowned self] isOn in
            guard !isApplying else { return }
            controller.change { $0.setSearchMenuEntry(id: row.id, enabled: isOn) }
        }
        switches[row.id] = toggle
        gesto_box_append(box, toggle)

        let texts = gesto_box_new(1, 2)!
        gesto_widget_set_hexpand(texts, 1)
        gesto_box_append(texts, gesto_label_new(row.title)!)
        if let subtitle = row.subtitle {
            let url = hint(subtitle)
            gesto_label_set_single_line(url)
            gesto_box_append(texts, url)
        }
        gesto_box_append(box, texts)

        let up = gesto_button_new("↑")!
        gesto_widget_set_sensitive(up, row.canMoveUp ? 1 : 0)
        onClicked(up) { [unowned self] in
            controller.change { SearchMenuPaneModel.move(&$0, id: row.id, by: -1) }
        }
        gesto_box_append(box, up)
        let down = gesto_button_new("↓")!
        gesto_widget_set_sensitive(down, row.canMoveDown ? 1 : 0)
        onClicked(down) { [unowned self] in
            controller.change { SearchMenuPaneModel.move(&$0, id: row.id, by: 1) }
        }
        gesto_box_append(box, down)

        if !row.isFixed, let subtitle = row.subtitle {
            let edit = gesto_button_new(Localization.text(de: "Bearbeiten…", en: "Edit…"))!
            onClicked(edit) { [unowned self] in editEngine(id: row.id, name: row.title, urlTemplate: subtitle) }
            gesto_box_append(box, edit)
            let remove = gesto_button_new(Localization.text(de: "Entfernen", en: "Remove"))!
            onClicked(remove) { [unowned self] in
                controller.change { $0.removeSearchMenuEntry(id: row.id) }
            }
            gesto_box_append(box, remove)
        }
        return box
    }

    // MARK: Dialogs

    private func addEngine() {
        guard let parent = parentWindow else { return }
        SearchEngineEditor.present(parent: parent, title: SearchMenuPaneModel.addTitle, name: "", urlTemplate: "") { [unowned self] name, url in
            change { $0.addSearchWebEntry(name: name, urlTemplate: url, id: UUID().uuidString) }
        }
    }

    private func editEngine(id: String, name: String, urlTemplate: String) {
        guard let parent = parentWindow else { return }
        SearchEngineEditor.present(parent: parent, title: SearchMenuPaneModel.editTitle, name: name, urlTemplate: urlTemplate) { [unowned self] name, url in
            change { $0.updateSearchWebEntry(id: id, name: name, urlTemplate: url) }
        }
    }

    private func confirmReset() {
        guard let parent = parentWindow else { return }
        QuestionDialog.present(
            parent: parent,
            title: SearchMenuPaneModel.resetTitle,
            message: SearchMenuPaneModel.resetMessage,
            actionTitle: SearchMenuPaneModel.resetTitle
        ) { [unowned self] in
            controller.change { ResettableSetting.searchMenu.reset(in: &$0) }
        }
    }

    /// Runs `body` on the settings under the file lock and returns the message for the dialog, `nil` when the
    /// change is saved. A file that could not be written says so, and the dialog stays open.
    private func change(_ body: (inout GestoSettings) -> SearchEntryChange) -> String? {
        var result = SearchEntryChange.notFound
        let written = controller.change { result = body(&$0) }
        return written ? SearchMenuPaneModel.message(for: result) : SearchMenuPaneModel.saveFailedMessage
    }
}
#endif
