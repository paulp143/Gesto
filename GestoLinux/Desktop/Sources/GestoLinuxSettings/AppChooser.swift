#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit

/// The dialog that creates a profile (issue #347): the installed apps with a search field, and below it the name
/// and the identifier of the chosen one, both editable, so an app can also be entered by hand. The list is read
/// when the dialog opens.
///
/// The dialog owns itself: the button callbacks hold it, and GTK releases them when the window is gone.
final class AppChooser {
    private let controller: SettingsController
    private let bases: [BundledProfileBase]
    /// Called with the identifier of the profile to open and what to tell about it.
    private let opened: (String, String?) -> Void
    private let choices: [AppChoice]
    private let window: Widget
    private let list: Widget
    private let nameEntry: Widget
    private let identifierEntry: Widget
    private let derivedHint: Widget
    private let message: Widget

    static func present(parent: Widget, controller: SettingsController, bases: [BundledProfileBase],
                        opened: @escaping (String, String?) -> Void) {
        _ = AppChooser(parent: parent, controller: controller, bases: bases, opened: opened)
    }

    private init(parent: Widget, controller: SettingsController, bases: [BundledProfileBase],
                 opened: @escaping (String, String?) -> Void) {
        // Every stored property first: the handlers below capture `self`.
        self.controller = controller
        self.bases = bases
        self.opened = opened
        choices = AppChoiceList.choices(
            installed: Self.installedPrograms(), openWindowClasses: Self.openWindowClasses(), settings: controller.settings, bases: bases)
        window = gesto_dialog_window_new(parent, Localization.text(de: "App hinzufügen", en: "Add App"), 460, 620)
        list = gesto_box_new(1, 4)
        nameEntry = gesto_entry_new(Localization.text(de: "Name", en: "Name"))
        identifierEntry = gesto_entry_new(Localization.text(de: "Kennung (Fensterklasse)", en: "Identifier (window class)"))
        derivedHint = hint(Localization.text(
            de: "Die Kennung ist aus dem Programmeintrag abgeleitet. Wechsle in die App: Steht in der Hilfeleiste „Gesten · Kennung“, stimmt sie.",
            en: "The identifier is derived from the program entry. Switch to the app: if the help bar shows “Gestures · identifier”, it is right."
        ))
        message = hint("")

        let content = gesto_box_new(1, 10)!
        gesto_widget_set_margins(content, 16)
        let search = gesto_search_entry_new(Localization.text(de: "Apps suchen", en: "Search apps"))!
        gesto_box_append(content, search)
        gesto_box_append(content, gesto_scrolled_new(list))
        gesto_box_append(content, settingsRow(Localization.text(de: "Name", en: "Name"), control: nameEntry))
        gesto_box_append(content, settingsRow(Localization.text(de: "Kennung", en: "Identifier"), control: identifierEntry))
        gesto_widget_set_visible(derivedHint, 0)
        gesto_box_append(content, derivedHint)
        gesto_widget_set_visible(message, 0)
        gesto_box_append(content, message)

        let actions = gesto_box_new(0, 6)!
        let cancel = gesto_button_new(Localization.text(de: "Abbrechen", en: "Cancel"))!
        let create = gesto_button_new(Localization.text(de: "Profil anlegen", en: "Create Profile"))!
        onClicked(cancel) { [self] in gesto_window_close(window) }
        onClicked(create) { [self] in save() }
        gesto_box_append(actions, cancel)
        gesto_box_append(actions, create)
        gesto_window_set_default_button(window, create)
        gesto_box_append(content, actions)

        onSearchChanged(search) { [self] text in show(AppChoiceList.matching(text, in: choices)) }
        show(choices)
        gesto_window_set_child(window, content)
        gesto_window_present(window)
    }

    private static func installedPrograms() -> [InstalledProgram] {
        final class Collector {
            var programs: [InstalledProgram] = []
        }
        let collector = Collector()
        gesto_installed_apps({ context, id, name, wmClass, executable, commandLine, shown in
            guard let context, let id, let name else { return }
            Unmanaged<Collector>.fromOpaque(context).takeUnretainedValue().programs.append(InstalledProgram(
                desktopID: String(cString: id), name: String(cString: name),
                startupWMClass: wmClass.map { String(cString: $0) }, executable: executable.map { String(cString: $0) },
                isShown: shown != 0, commandLine: commandLine.map { String(cString: $0) }
            ))
        }, Unmanaged.passUnretained(collector).toOpaque())
        return collector.programs
    }

    /// Empty under Wayland, where Gesto reads no window list.
    private static func openWindowClasses() -> [String] {
        final class Collector {
            var classes: [String] = []
        }
        let collector = Collector()
        _ = gesto_x11_open_windows({ context, bytes, length in
            guard let context, let bytes, length > 0,
                  let identifier = WMClass.appIdentifier(
                      fromProperty: Array(UnsafeBufferPointer(start: bytes, count: Int(length))))
            else { return }
            Unmanaged<Collector>.fromOpaque(context).takeUnretainedValue().classes.append(identifier)
        }, Unmanaged.passUnretained(collector).toOpaque())
        return collector.classes
    }

    private func show(_ shown: [AppChoice]) {
        gesto_box_remove_all(list)
        if shown.isEmpty {
            gesto_box_append(list, hint(Localization.text(de: "Keine passende App gefunden.", en: "No matching app found.")))
        }
        for choice in shown {
            var title = "\(choice.name)  ·  \(choice.identifier)"
            if choice.isOpen { title += Localization.text(de: "  (offen)", en: "  (open)") }
            if choice.hasProfile { title += Localization.text(de: "  (hat schon ein Profil)", en: "  (has a profile)") }
            let button = gesto_button_new(title)!
            onClicked(button) { [self] in choose(choice) }
            gesto_box_append(list, button)
        }
    }

    private func choose(_ choice: AppChoice) {
        gesto_entry_set_text(nameEntry, choice.name)
        gesto_entry_set_text(identifierEntry, choice.identifier)
        gesto_widget_set_visible(derivedHint, choice.source == .derived ? 1 : 0)
        gesto_widget_set_visible(message, 0)
    }

    private func save() {
        let identifier = Self.text(identifierEntry)
        let name = Self.text(nameEntry)
        guard let app = LauncherApp(bundleIdentifier: identifier, name: name) else {
            return show(message: Localization.text(
                de: "Die Kennung darf nicht leer sein und keine Leerzeichen enthalten.",
                en: "The identifier must not be empty or contain spaces."
            ))
        }
        var result = AppProfileCreation.rejected
        guard controller.change({ result = $0.createAppProfile(app, bundled: bases) }) else {
            return show(message: Localization.text(de: "Konnte nicht gespeichert werden.", en: "Could not save."))
        }
        switch result {
        case .created(let identifier), .restored(let identifier):
            finish(identifier, note: nil)
        case .alreadyExists(let identifier):
            finish(identifier, note: Localization.text(
                de: "Für \(app.name) gibt es schon ein Profil.", en: "There is already a profile for \(app.name)."
            ))
        case .rejected:
            show(message: Localization.text(de: "Die Kennung ist nicht gültig.", en: "The identifier is not valid."))
        }
    }

    private func finish(_ identifier: String, note: String?) {
        opened(identifier, note)
        gesto_window_close(window)
    }

    private func show(message text: String) {
        gesto_label_set_text(message, text)
        gesto_widget_set_visible(message, 1)
    }

    private static func text(_ entry: Widget) -> String {
        gesto_entry_get_text(entry).map { String(cString: $0) } ?? ""
    }
}
#endif
