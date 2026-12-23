#if os(Linux)
import CGestoGtk
import Foundation
import GestoCore
import GestoLinuxKit

/// The dialog that adds a gesture or changes one (issues #172, #343, #344). The gesture is drawn with any mouse
/// button, or built with the direction buttons; the stroke stays in the dialog. All decisions are
/// `GestureEditorModel`'s; this class only shows them.
///
/// The dialog owns itself: the button callbacks hold it, and GTK releases them when the window is gone.
final class GestureEditor {
    private let controller: SettingsController
    private var model: GestureEditorModel
    private let window: Widget
    private let preview: Widget
    private let dropdown: Widget
    private let note: Widget
    private let message: Widget
    private let applyButton: Widget
    /// Set while the dropdown is updated from the model, so its signal does not write the value back.
    private var isApplying = false

    static func present(parent: Widget, scope: GestureScope, mode: GestureEditorModel.Mode, controller: SettingsController) {
        _ = GestureEditor(parent: parent, scope: scope, mode: mode, controller: controller)
    }

    private init(parent: Widget, scope: GestureScope, mode: GestureEditorModel.Mode, controller: SettingsController) {
        // Every stored property first: the click handlers below capture `self`.
        self.controller = controller
        model = GestureEditorModel(scope: scope, mode: mode, settings: controller.settings)
        window = gesto_dialog_window_new(parent, model.windowTitle, 400, 600)
        preview = gesto_label_new("–")
        dropdown = Self.makeDropdown([Localization.text(de: "Aktion wählen …", en: "Choose an action …")] + model.choices.map(\.title))
        note = hint("")
        message = hint("")
        applyButton = gesto_button_new(Localization.text(de: "Übernehmen", en: "Apply"))

        let content = gesto_box_new(1, 12)!
        gesto_widget_set_margins(content, 16)
        gesto_box_append(content, heading(model.windowTitle))
        gesto_widget_add_class(preview, "title-1")
        gesto_box_append(content, preview)

        let settings = controller.settings
        let color: UInt32 = if case .rgb(let value) = settings.trailStyle.color {
            value & 0xFFFFFF
        } else {
            AgentOverlayLayout.defaultTrailColor
        }
        let area = gesto_stroke_area_new(340, 200, Int32(settings.trailStyle.width), color)!
        onStrokeDrawn(area) { [self] phase, x, y in
            guard let phase = GestureDrawing.Phase(rawValue: phase) else { return }
            model.draw(phase, x: x, y: y)
            refresh()
        }
        gesto_box_append(content, hint(Localization.text(de: "Mit gedrückter Maustaste zeichnen.", en: "Hold a mouse button and draw.")))
        gesto_box_append(content, area)

        let directions = gesto_box_new(0, 6)!
        for direction in [Direction.up, .down, .left, .right] {
            let button = gesto_button_new(String(direction.symbol))!
            onClicked(button) { [self] in
                model.append(direction)
                refresh()
            }
            gesto_box_append(directions, button)
        }
        let back = gesto_button_new(Localization.text(de: "Letzte entfernen", en: "Remove Last"))!
        onClicked(back) { [self] in
            model.removeLast()
            refresh()
        }
        gesto_box_append(directions, back)
        gesto_box_append(content, directions)

        gesto_box_append(content, settingsRow(Localization.text(de: "Aktion", en: "Action"), control: dropdown))
        onDropdownSelected(dropdown) { [self] index in
            guard !isApplying else { return }
            model.choose(index == 0 ? nil : index - 1)
            refresh()
        }

        gesto_box_append(content, note)
        gesto_box_append(content, message)

        let actions = gesto_box_new(0, 6)!
        let cancel = gesto_button_new(Localization.text(de: "Abbrechen", en: "Cancel"))!
        onClicked(cancel) { [self] in gesto_window_close(window) }
        onClicked(applyButton) { [self] in save() }
        gesto_box_append(actions, cancel)
        gesto_box_append(actions, applyButton)
        gesto_box_append(content, actions)

        gesto_window_set_child(window, content)
        refresh()
        gesto_window_present(window)
    }

    /// The dropdown texts are copied by GTK, so they are freed here.
    private static func makeDropdown(_ items: [String]) -> Widget {
        let copies: [UnsafeMutablePointer<CChar>?] = items.map { strdup($0) }
        defer { copies.forEach { free($0) } }
        let pointers: [UnsafePointer<CChar>?] = copies.map { $0.map { UnsafePointer($0) } }
        return gesto_dropdown_new(pointers, Int32(pointers.count))!
    }

    private func save() {
        var outcome = GestureSaveOutcome.saved
        let written = controller.change { [self] settings in
            outcome = model.save(shortcutTitle: "", in: &settings)
        }
        if !written {
            show(message: Localization.text(de: "Konnte nicht gespeichert werden.", en: "Could not save."))
        } else if case .refused(let text) = outcome {
            show(message: text)
        } else {
            gesto_window_close(window)
        }
    }

    private func show(message text: String?) {
        gesto_label_set_text(message, text ?? "")
        gesto_widget_set_visible(message, text == nil ? 0 : 1)
    }

    private func refresh() {
        let gesture = model.displayedGesture
        gesto_label_set_text(preview, gesture.isEmpty ? "–" : gesture.description)
        isApplying = true
        gesto_dropdown_set_selected(dropdown, Int32(model.selectedChoice.map { $0 + 1 } ?? 0))
        isApplying = false
        gesto_label_set_text(note, model.note ?? "")
        gesto_widget_set_visible(note, model.note == nil ? 0 : 1)
        show(message: model.message)
        gesto_widget_set_sensitive(applyButton, model.canSave ? 1 : 0)
    }
}
#endif
