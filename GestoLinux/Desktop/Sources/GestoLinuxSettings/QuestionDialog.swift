#if os(Linux)
import CGestoGtk
import GestoCore

/// A modal question with two answers (issue #230): the action and "Abbrechen". Closing the window cancels, so
/// nothing happens unless the user presses the action button.
///
/// The dialog owns itself: the button callbacks hold it, and GTK releases them when the window is gone.
final class QuestionDialog {
    private let window: Widget

    static func present(parent: Widget, title: String, message: String, actionTitle: String, action: @escaping () -> Void) {
        _ = QuestionDialog(parent: parent, title: title, message: message, actionTitle: actionTitle, action: action)
    }

    private init(parent: Widget, title: String, message: String, actionTitle: String, action: @escaping () -> Void) {
        window = gesto_dialog_window_new(parent, title, 380, 160)
        let content = gesto_box_new(1, 12)!
        gesto_widget_set_margins(content, 16)
        gesto_box_append(content, heading(title))
        let text = gesto_label_new(message)!
        gesto_label_set_wrap(text, 1)
        gesto_box_append(content, text)

        let actions = gesto_box_new(0, 6)!
        let cancel = gesto_button_new(Localization.text(de: "Abbrechen", en: "Cancel"))!
        let confirm = gesto_button_new(actionTitle)!
        onClicked(cancel) { [self] in gesto_window_close(window) }
        onClicked(confirm) { [self] in
            gesto_window_close(window)
            action()
        }
        gesto_box_append(actions, cancel)
        gesto_box_append(actions, confirm)
        gesto_box_append(content, actions)

        gesto_window_set_child(window, content)
        gesto_window_present(window)
    }
}
#endif
