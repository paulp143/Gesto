#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit

/// The "Gesten" tab (issue #172): the global gestures with their action, an on/off switch, a button to
/// change the gesture and one to go back to the default.
final class GesturesPane {
    let root: Widget
    /// The window the editor dialog sits on; set once the window exists.
    var parentWindow: Widget?

    private let controller: SettingsController
    /// Names the trigger in use above the gesture list (issue #282).
    private let triggerHint: Widget
    private var list: GestureListView!
    /// Shown instead of the rows when the search finds nothing (issue #177).
    private let noResults: Widget
    /// The search text, parsed once per change.
    private var query = GestureSearchQuery("")

    init(controller: SettingsController) {
        self.controller = controller
        root = gesto_box_new(1, 8)
        gesto_widget_set_margins(root, 16)
        gesto_box_append(root, heading(Localization.text(de: "Gesten", en: "Gestures")))
        triggerHint = hint(LinuxTriggerPresentation.gesturesHint(controller.settings.gestureTrigger))
        gesto_box_append(root, triggerHint)
        let add = gesto_button_new(Localization.text(de: "Geste hinzufügen …", en: "Add Gesture …"))!
        gesto_box_append(root, add)
        let search = gesto_search_entry_new(GesturesPaneModel.searchPlaceholder)!
        gesto_box_append(root, search)
        noResults = hint(GesturesPaneModel.noResultsText)
        gesto_widget_set_visible(noResults, 0)
        gesto_box_append(root, noResults)
        let listBox = gesto_box_new(1, 6)!
        gesto_box_append(root, gesto_scrolled_new(listBox))
        let resetAll = gesto_button_new(Localization.text(de: "Alle Gesten zurücksetzen", en: "Reset All Gestures"))!
        onClicked(resetAll) { [unowned self] in
            self.controller.change { $0.resetAllGlobalBindings() }
        }
        gesto_box_append(root, resetAll)

        list = GestureListView(scope: .global, controller: controller) { [unowned self] row in self.change(row) }
        gesto_box_append(listBox, list.root)

        // After every stored property is set: the handler captures `self`.
        onClicked(add) { [unowned self] in openEditor(.add) }
        onSearchChanged(search) { [unowned self] text in
            query = GestureSearchQuery(text)
            refresh()
        }
        refresh()
        controller.onChange { [unowned self] settings in self.settingsChanged(settings) }
    }

    // MARK: Updating

    private func refresh() {
        let rows = GesturesPaneModel.rows(controller.settings, defaults: LinuxActionMap.defaults, matching: query)
        list.update(rows)
        gesto_widget_set_visible(noResults, rows.isEmpty && !query.isEmpty ? 1 : 0)
    }

    private func settingsChanged(_ settings: GestoSettings) {
        gesto_label_set_text(triggerHint, LinuxTriggerPresentation.gesturesHint(settings.gestureTrigger))
        refresh()
    }

    private func change(_ row: GestureRow) {
        openEditor(.change(row.gesture))
    }

    private func openEditor(_ mode: GestureEditorModel.Mode) {
        guard let parent = parentWindow else { return }
        GestureEditor.present(parent: parent, scope: .global, mode: mode, controller: controller)
    }
}
#endif
