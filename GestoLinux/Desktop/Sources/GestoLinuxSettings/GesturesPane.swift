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
    private let list: Widget
    /// Shown instead of the rows when the search finds nothing (issue #177).
    private let noResults: Widget
    /// The search text, parsed once per change.
    private var query = GestureSearchQuery("")
    private var rows: [GestureRow] = []
    private var switches: [Gesture: Widget] = [:]
    /// Set while a switch is updated from the settings, so its signal does not write the value back.
    private var isApplying = false
    private var isRebuildScheduled = false

    init(controller: SettingsController) {
        self.controller = controller
        root = gesto_box_new(1, 8)
        gesto_widget_set_margins(root, 16)
        gesto_box_append(root, heading(Localization.text(de: "Gesten", en: "Gestures")))
        triggerHint = hint(LinuxTriggerPresentation.gesturesHint(controller.settings.gestureTrigger))
        gesto_box_append(root, triggerHint)
        let search = gesto_search_entry_new(GesturesPaneModel.searchPlaceholder)!
        gesto_box_append(root, search)
        noResults = hint(GesturesPaneModel.noResultsText)
        gesto_widget_set_visible(noResults, 0)
        gesto_box_append(root, noResults)
        list = gesto_box_new(1, 6)
        gesto_box_append(root, gesto_scrolled_new(list))
        let resetAll = gesto_button_new(Localization.text(de: "Alle Gesten zurücksetzen", en: "Reset All Gestures"))!
        onClicked(resetAll) { [unowned self] in
            self.controller.change { $0.resetAllGlobalBindings() }
        }
        gesto_box_append(root, resetAll)

        onSearchChanged(search) { [unowned self] text in
            // Not inside the signal of a row: the search entry is no row, so the list may be rebuilt at once.
            query = GestureSearchQuery(text)
            rebuild()
        }
        rebuild()
        controller.onChange { [unowned self] settings in self.settingsChanged(settings) }
    }

    // MARK: Updating

    private func currentRows(_ settings: GestoSettings) -> [GestureRow] {
        GesturesPaneModel.rows(settings, defaults: LinuxActionMap.defaults, matching: query)
    }

    /// The settings changed, here or elsewhere. A switch that only flipped is updated in place; anything
    /// else rebuilds the list on the next main loop pass (never inside the signal of a row that is about
    /// to disappear).
    private func settingsChanged(_ settings: GestoSettings) {
        gesto_label_set_text(triggerHint, LinuxTriggerPresentation.gesturesHint(settings.gestureTrigger))
        let next = currentRows(settings)
        guard next != rows else { return }
        if Self.sameStructure(next, rows) {
            rows = next
            isApplying = true
            for row in next {
                if let toggle = switches[row.gesture] { gesto_switch_set_active(toggle, row.isEnabled ? 1 : 0) }
            }
            isApplying = false
        } else if !isRebuildScheduled {
            isRebuildScheduled = true
            afterCurrentEvent { [unowned self] in self.rebuild() }
        }
    }

    /// Same rows apart from the on/off state.
    private static func sameStructure(_ a: [GestureRow], _ b: [GestureRow]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy {
            $0.gesture == $1.gesture && $0.title == $1.title && $0.isChanged == $1.isChanged
                && ($0.action == nil) == ($1.action == nil)
        }
    }

    private func rebuild() {
        isRebuildScheduled = false
        rows = currentRows(controller.settings)
        gesto_box_remove_all(list)
        switches = [:]
        for row in rows {
            gesto_box_append(list, makeRow(row))
        }
        gesto_widget_set_visible(noResults, rows.isEmpty && !query.isEmpty ? 1 : 0)
    }

    private func makeRow(_ row: GestureRow) -> Widget {
        let box = gesto_box_new(0, 12)!
        let arrows = gesto_label_new(row.arrows)!
        gesto_label_set_width_chars(arrows, 9)
        gesto_widget_add_class(arrows, "heading")
        gesto_box_append(box, arrows)
        let title = gesto_label_new(row.title)!
        gesto_widget_set_hexpand(title, 1)
        gesto_box_append(box, title)

        if let action = row.action {
            let toggle = gesto_switch_new()!
            gesto_switch_set_active(toggle, row.isEnabled ? 1 : 0)
            onSwitchChanged(toggle) { [unowned self] isOn in
                guard !isApplying else { return }
                controller.change { $0.setAction(action, enabled: isOn) }
            }
            switches[row.gesture] = toggle
            gesto_box_append(box, toggle)
        }

        let change = gesto_button_new(Localization.text(de: "Ändern…", en: "Change…"))!
        onClicked(change) { [unowned self] in
            guard let parent = parentWindow else { return }
            GestureEditor.present(parent: parent, actionTitle: row.title, settings: controller.settings) { [unowned self] newGesture in
                var moved = false
                controller.change { moved = $0.moveGlobalBinding(from: row.gesture, to: newGesture, defaults: LinuxActionMap.defaults) }
                return moved
            }
        }
        gesto_box_append(box, change)

        if row.isChanged {
            let reset = gesto_button_new("↺")!
            onClicked(reset) { [unowned self] in
                controller.change { $0.resetGlobalBinding(for: row.gesture) }
            }
            gesto_box_append(box, reset)
        }
        return box
    }
}
#endif
