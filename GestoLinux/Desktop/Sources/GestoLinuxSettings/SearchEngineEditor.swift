#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit

/// The dialog that adds or edits a web search of the search menu (issue #230): a name and an address with `%s`
/// for the search term. "Sichern" (also Enter in a field) asks `apply`; a refusal shows its message in the dialog,
/// which stays open. "Abbrechen" and closing the window change nothing.
///
/// The dialog owns itself: the button callbacks hold it, and GTK releases them when the window is gone.
final class SearchEngineEditor {
    private let window: Widget
    private let nameEntry: Widget
    private let urlEntry: Widget
    private let message: Widget
    private let apply: (String, String) -> String?

    /// `apply` gets the entered name and address and returns the message to show, or `nil` when they were saved,
    /// which closes the dialog.
    static func present(
        parent: Widget,
        title: String,
        name: String,
        urlTemplate: String,
        apply: @escaping (String, String) -> String?
    ) {
        _ = SearchEngineEditor(parent: parent, title: title, name: name, urlTemplate: urlTemplate, apply: apply)
    }

    private init(parent: Widget, title: String, name: String, urlTemplate: String, apply: @escaping (String, String) -> String?) {
        // Every stored property first: the click handlers below capture `self`.
        self.apply = apply
        window = gesto_dialog_window_new(parent, title, 460, 240)
        nameEntry = gesto_entry_new(SearchMenuPaneModel.namePlaceholder)
        urlEntry = gesto_entry_new(SearchMenuPaneModel.urlPlaceholder)
        message = hint("")

        let content = gesto_box_new(1, 12)!
        gesto_widget_set_margins(content, 16)
        gesto_box_append(content, heading(title))
        gesto_entry_set_text(nameEntry, name)
        gesto_entry_set_text(urlEntry, urlTemplate)
        gesto_box_append(content, nameEntry)
        gesto_box_append(content, urlEntry)
        gesto_widget_set_visible(message, 0)
        gesto_box_append(content, message)

        let actions = gesto_box_new(0, 6)!
        let cancel = gesto_button_new(Localization.text(de: "Abbrechen", en: "Cancel"))!
        let save = gesto_button_new(Localization.text(de: "Sichern", en: "Save"))!
        onClicked(cancel) { [self] in gesto_window_close(window) }
        onClicked(save) { [self] in
            if let text = self.apply(Self.text(nameEntry), Self.text(urlEntry)) {
                gesto_label_set_text(message, text)
                gesto_widget_set_visible(message, 1)
            } else {
                gesto_window_close(window)
            }
        }
        gesto_box_append(actions, cancel)
        gesto_box_append(actions, save)
        gesto_window_set_default_button(window, save)
        gesto_box_append(content, actions)

        gesto_window_set_child(window, content)
        gesto_window_present(window)
    }

    private static func text(_ entry: Widget) -> String {
        gesto_entry_get_text(entry).map { String(cString: $0) } ?? ""
    }
}
#endif
