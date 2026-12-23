#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit

/// The dialog that changes the gesture of a binding (issue #172, #343). The gesture is drawn with any mouse
/// button, or built with the direction buttons. The stroke stays in the dialog.
///
/// The dialog owns itself: the button callbacks hold it, and GTK releases them when the window is gone.
final class GestureEditor {
    private let window: Widget
    private let preview: Widget
    private let message: Widget
    private let applyButton: Widget
    private let apply: (Gesture) -> Bool
    private var gesture = Gesture.empty
    private var drawing: GestureDrawing

    /// `apply` returns `false` if the new gesture is not allowed (already bound); the dialog then stays
    /// open and says so.
    static func present(parent: Widget, actionTitle: String, settings: GestoSettings, apply: @escaping (Gesture) -> Bool) {
        _ = GestureEditor(parent: parent, actionTitle: actionTitle, settings: settings, apply: apply)
    }

    private init(parent: Widget, actionTitle: String, settings: GestoSettings, apply: @escaping (Gesture) -> Bool) {
        // Every stored property first: the click handlers below capture `self`.
        self.apply = apply
        drawing = GestureDrawing(configuration: settings.recognizerConfiguration)
        window = gesto_dialog_window_new(parent, Localization.text(de: "Geste ändern", en: "Change Gesture"), 400, 500)
        preview = gesto_label_new("–")
        message = hint("")
        applyButton = gesto_button_new(Localization.text(de: "Übernehmen", en: "Apply"))

        let content = gesto_box_new(1, 12)!
        gesto_widget_set_margins(content, 16)
        gesto_box_append(content, heading(Localization.text(de: "Neue Geste für „\(actionTitle)“", en: "New gesture for “\(actionTitle)”")))
        gesto_widget_add_class(preview, "title-1")
        gesto_box_append(content, preview)

        let color: UInt32 = if case .rgb(let value) = settings.trailStyle.color {
            value & 0xFFFFFF
        } else {
            AgentOverlayLayout.defaultTrailColor
        }
        let area = gesto_stroke_area_new(340, 200, Int32(settings.trailStyle.width), color)!
        onStrokeDrawn(area) { [self] phase, x, y in stroke(phase, x, y) }
        gesto_box_append(content, hint(Localization.text(de: "Mit gedrückter Maustaste zeichnen.", en: "Hold a mouse button and draw.")))
        gesto_box_append(content, area)

        let directions = gesto_box_new(0, 6)!
        for direction in [Direction.up, .down, .left, .right] {
            let button = gesto_button_new(String(direction.symbol))!
            onClicked(button) { [self] in
                gesture = GestureEntry.appending(direction, to: gesture, maximum: RecognizerConfiguration.defaultMaximumDirections)
                refresh()
            }
            gesto_box_append(directions, button)
        }
        let back = gesto_button_new(Localization.text(de: "Letzte entfernen", en: "Remove Last"))!
        onClicked(back) { [self] in
            gesture = GestureEntry.removingLast(from: gesture)
            refresh()
        }
        gesto_box_append(directions, back)
        gesto_box_append(content, directions)

        gesto_widget_set_visible(message, 0)
        gesto_box_append(content, message)

        let actions = gesto_box_new(0, 6)!
        let cancel = gesto_button_new(Localization.text(de: "Abbrechen", en: "Cancel"))!
        onClicked(cancel) { [self] in gesto_window_close(window) }
        onClicked(applyButton) { [self] in
            if self.apply(gesture) {
                gesto_window_close(window)
            } else {
                gesto_label_set_text(message, Localization.text(de: "Diese Geste ist schon belegt oder ungültig.", en: "This gesture is already taken or invalid."))
                gesto_widget_set_visible(message, 1)
            }
        }
        gesto_box_append(actions, cancel)
        gesto_box_append(actions, applyButton)
        gesto_box_append(content, actions)

        gesto_window_set_child(window, content)
        refresh()
        gesto_window_present(window)
    }

    private func stroke(_ phase: Int32, _ x: Double, _ y: Double) {
        guard let phase = GestureDrawing.Phase(rawValue: phase) else { return }
        switch drawing.handle(phase, x: x, y: y) {
        case .none:
            if phase == .cancelled { refresh() }
        case .directions(let next):
            gesto_label_set_text(preview, next.description)
        case .finished(.gesture(let next)):
            gesture = next
            refresh()
        case .finished(.click), .finished(.overflow), .finished(.interrupted):
            refresh()
            gesto_label_set_text(message, Localization.text(de: "Nicht erkannt, bitte noch einmal zeichnen.", en: "Not recognized, please draw again."))
            gesto_widget_set_visible(message, 1)
        }
    }

    private func refresh() {
        gesto_label_set_text(preview, gesture.isEmpty ? "–" : gesture.description)
        gesto_widget_set_sensitive(applyButton, gesture.isEmpty ? 0 : 1)
        gesto_widget_set_visible(message, 0)
    }
}
#endif
