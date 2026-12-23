#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit

/// The rows of one gesture scope (issues #172, #344): the gesture, its action, an on/off switch, a button to change
/// the gesture, and buttons to reset, remove or restore it. The "Gesten" tab and the app profiles share it.
final class GestureListView {
    let root: Widget

    private let scope: GestureScope
    private let controller: SettingsController
    /// Opens the gesture dialog for a row.
    private let edit: (GestureRow) -> Void
    private var rows: [GestureRow] = []
    private var switches: [Gesture: Widget] = [:]
    private var isBuilt = false
    private var isRebuildScheduled = false
    /// Set while a switch is updated from the settings, so its signal does not write the value back.
    private var isApplying = false

    init(scope: GestureScope, controller: SettingsController, edit: @escaping (GestureRow) -> Void) {
        self.scope = scope
        self.controller = controller
        self.edit = edit
        root = gesto_box_new(1, 6)
    }

    /// Shows `next`. A switch that only flipped is updated in place; anything else rebuilds the list on the next
    /// main loop pass, never inside the signal of a row that is about to disappear.
    func update(_ next: [GestureRow]) {
        if isBuilt, next == rows { return }
        if isBuilt, Self.sameStructure(next, rows) {
            rows = next
            isApplying = true
            for row in next {
                if let toggle = switches[row.gesture] { gesto_switch_set_active(toggle, row.isEnabled ? 1 : 0) }
            }
            isApplying = false
            return
        }
        rows = next
        guard isBuilt else {
            isBuilt = true
            build()
            return
        }
        guard !isRebuildScheduled else { return }
        isRebuildScheduled = true
        afterCurrentEvent { [unowned self] in
            self.isRebuildScheduled = false
            self.build()
        }
    }

    /// Same rows apart from the on/off state.
    private static func sameStructure(_ a: [GestureRow], _ b: [GestureRow]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy {
            $0.gesture == $1.gesture && $0.title == $1.title && $0.state == $1.state && $0.caption == $1.caption
                && $0.canReset == $1.canReset && $0.canRemove == $1.canRemove && ($0.action == nil) == ($1.action == nil)
        }
    }

    private func build() {
        gesto_box_remove_all(root)
        switches = [:]
        for row in rows {
            gesto_box_append(root, makeRow(row))
        }
    }

    private func makeRow(_ row: GestureRow) -> Widget {
        let box = gesto_box_new(0, 12)!
        let arrows = gesto_label_new(row.arrows)!
        gesto_label_set_width_chars(arrows, 9)
        gesto_widget_add_class(arrows, "heading")
        gesto_box_append(box, arrows)

        let texts = gesto_box_new(1, 0)!
        gesto_widget_set_hexpand(texts, 1)
        let title = gesto_label_new(row.title)!
        gesto_box_append(texts, title)
        if let caption = row.caption {
            gesto_box_append(texts, hint(caption))
        }
        gesto_box_append(box, texts)
        if row.state == .removed {
            gesto_widget_add_class(arrows, "dim-label")
            gesto_widget_add_class(title, "dim-label")
        }

        switch row.state {
        case .active:
            appendActiveControls(row, to: box)
        case .removed:
            let restore = gesto_button_new(Localization.text(de: "Wiederherstellen", en: "Restore"))!
            onClicked(restore) { [unowned self] in
                controller.change { scope.reset(row.gesture, in: &$0) }
            }
            gesto_box_append(box, restore)
        case .template:
            let activate = gesto_button_new(Localization.text(de: "Aktivieren", en: "Activate"))!
            onClicked(activate) { [unowned self] in
                controller.change { scope.activateTemplate(row.gesture, in: &$0) }
            }
            gesto_box_append(box, activate)
        case .unavailable:
            break
        }
        return box
    }

    private func appendActiveControls(_ row: GestureRow, to box: Widget) {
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
        onClicked(change) { [unowned self] in edit(row) }
        gesto_box_append(box, change)

        if row.canReset {
            let reset = gesto_button_new("↺")!
            gesto_widget_set_tooltip(reset, Localization.text(de: "Auf Standard zurücksetzen", en: "Reset to Default"))
            onClicked(reset) { [unowned self] in
                controller.change { scope.reset(row.gesture, in: &$0) }
            }
            gesto_box_append(box, reset)
        }
        if row.canRemove {
            let remove = gesto_button_new("✕")!
            gesto_widget_set_tooltip(remove, Localization.text(de: "Entfernen", en: "Remove"))
            onClicked(remove) { [unowned self] in
                controller.change { scope.remove(row.gesture, in: &$0) }
            }
            gesto_box_append(box, remove)
        }
    }
}
#endif
