#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit
import GestoLinuxSystem

/// The "Apps" tab (issues #172, #346): the list of the app profiles and, in the same tab, the editing page of one
/// of them. Profiles from files are loaded once, like the daemon does: the user's own folder first, then the ones
/// that come with Gesto.
final class AppsPane {
    let root: Widget
    /// The window the dialogs sit on; set once the window exists.
    var parentWindow: Widget?

    private let controller: SettingsController
    private let bases: [BundledProfileBase]
    private let overview: Widget
    private let detail: Widget
    private let list: Widget
    /// Rows of the other apps, and the "Browser" group with its rows. Created once: a rebuild only refills them,
    /// so the group keeps its open state.
    private let otherBox: Widget
    private let browserBox: Widget
    private let browserExpander: Widget
    private var rows: [AppProfileRow] = []
    private var switches: [String: Widget] = [:]
    private var openProfile: AppProfileView?
    /// Set while a switch is updated from the settings, so its signal does not write the value back.
    private var isApplying = false
    private var isRebuildScheduled = false

    init(controller: SettingsController, userProfilesDirectory: String?, dataDirectory: String) {
        self.controller = controller
        var directories: [String] = []
        if let userProfilesDirectory { directories.append(userProfilesDirectory) }
        directories.append(dataDirectory + "/profiles")
        let files = DirectoryProfileStorage(directories: directories).loadProfileFiles()
        bases = ProfileCatalog.load(files, global: LinuxActionMap.defaults).catalog.profiles.map { BundledProfileBase($0) }

        root = gesto_box_new(1, 8)
        gesto_widget_set_margins(root, 16)
        overview = gesto_box_new(1, 8)
        detail = gesto_box_new(1, 8)
        gesto_widget_set_visible(detail, 0)
        gesto_box_append(root, overview)
        gesto_box_append(root, detail)

        gesto_box_append(overview, heading("Apps"))
        gesto_box_append(overview, hint(Localization.text(de: "Diese Apps haben eigene Gesten. Die Kennung ist der Fensterklassenname der App.", en: "These apps have their own gestures. The identifier is the window class name of the app.")))
        let add = gesto_button_new(Localization.text(de: "App hinzufügen …", en: "Add App …"))!
        gesto_box_append(overview, add)
        list = gesto_box_new(1, 10)
        otherBox = gesto_box_new(1, 10)
        browserBox = gesto_box_new(1, 10)
        browserExpander = gesto_expander_new(Localization.text(de: "Browser", en: "Browsers"), browserBox)
        gesto_widget_set_visible(browserExpander, 0)
        gesto_box_append(list, otherBox)
        gesto_box_append(list, browserExpander)
        gesto_box_append(overview, gesto_scrolled_new(list))
        let folder = userProfilesDirectory ?? "~/.config/gesto/profiles"
        gesto_box_append(overview, hint(Localization.text(
            de: "Eigene Profile: JSON-Dateien in \(folder). Die Kennung einer App zeigt `gesto --print-active-app`. Dateien werden beim Start von Gesto gelesen.",
            en: "Custom profiles: JSON files in \(folder). `gesto --print-active-app` shows the identifier of an app. Files are read when Gesto starts."
        )))

        rebuild()
        onClicked(add) { [unowned self] in
            guard let parent = parentWindow else { return }
            AppChooser.present(parent: parent, controller: controller, bases: bases) { [unowned self] identifier, note in
                open(identifier, note: note)
            }
        }
        controller.onChange { [unowned self] settings in self.settingsChanged(settings) }
    }

    // MARK: The list

    private func currentRows(_ settings: GestoSettings) -> [AppProfileRow] {
        AppsPaneModel.rows(settings, bases: bases)
    }

    /// A switch that only flipped is updated in place; anything else rebuilds the list on the next main loop pass,
    /// never inside the signal of a row that is about to disappear.
    private func settingsChanged(_ settings: GestoSettings) {
        openProfile?.update()
        let next = currentRows(settings)
        guard next != rows else { return }
        if Self.sameStructure(next, rows) {
            rows = next
            isApplying = true
            for row in next {
                if let toggle = switches[row.identifier] { gesto_switch_set_active(toggle, row.isEnabled ? 1 : 0) }
            }
            isApplying = false
        } else if !isRebuildScheduled {
            isRebuildScheduled = true
            afterCurrentEvent { [unowned self] in self.rebuild() }
        }
    }

    /// Same rows apart from the on/off state.
    private static func sameStructure(_ a: [AppProfileRow], _ b: [AppProfileRow]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy {
            $0.identifier == $1.identifier && $0.name == $1.name && $0.caption == $1.caption && $0.entries == $1.entries
                && $0.isBrowser == $1.isBrowser
        }
    }

    private func rebuild() {
        isRebuildScheduled = false
        rows = currentRows(controller.settings)
        gesto_box_remove_all(otherBox)
        gesto_box_remove_all(browserBox)
        switches = [:]
        let groups = AppsPaneModel.groups(rows)
        if rows.isEmpty {
            gesto_box_append(otherBox, hint(Localization.text(de: "Es wurden keine Profile gefunden.", en: "No profiles were found.")))
        }
        for row in groups.others {
            gesto_box_append(otherBox, makeRow(row))
        }
        for row in groups.browsers {
            gesto_box_append(browserBox, makeRow(row))
        }
        gesto_widget_set_visible(browserExpander, groups.browsers.isEmpty ? 0 : 1)
    }

    private func makeRow(_ row: AppProfileRow) -> Widget {
        let box = gesto_box_new(1, 2)!
        let header = gesto_box_new(0, 12)!
        let name = gesto_label_new(row.name)!
        gesto_widget_add_class(name, "heading")
        gesto_widget_set_hexpand(name, 1)
        gesto_box_append(header, name)
        if !row.caption.isEmpty { gesto_box_append(header, hint(row.caption)) }

        if !row.isOwn {
            let toggle = gesto_switch_new()!
            gesto_switch_set_active(toggle, row.isEnabled ? 1 : 0)
            switches[row.identifier] = toggle
            gesto_widget_set_sensitive(toggle, row.isStorable ? 1 : 0)
            gesto_box_append(header, toggle)
            onSwitchChanged(toggle) { [unowned self] isOn in
                guard !isApplying, let base = bases.first(where: { $0.bundleIdentifier == row.identifier }) else { return }
                controller.change { $0.setBundledProfileEnabled(isOn, base: base) }
            }
        }
        let edit = gesto_button_new(Localization.text(de: "Bearbeiten …", en: "Edit …"))!
        onClicked(edit) { [unowned self] in open(row.identifier) }
        gesto_box_append(header, edit)
        gesto_box_append(box, header)
        if row.name != row.identifier { gesto_box_append(box, hint(row.identifier)) }
        gesto_box_append(box, hint(row.entries.map { "\($0.arrows) \($0.label)" }.joined(separator: "     ")))
        return box
    }

    // MARK: The editing page

    /// Switches the tab to the page of `identifier`, with `note` at its top.
    func open(_ identifier: String, note: String? = nil) {
        afterCurrentEvent { [unowned self] in
            guard let view = AppProfileView(
                identifier: identifier, controller: controller, bases: bases, note: note,
                parent: { [unowned self] in parentWindow },
                close: { [unowned self] in closeProfile() },
                reload: { [unowned self] in open(identifier) }
            ) else { return }
            openProfile = view
            gesto_box_remove_all(detail)
            gesto_box_append(detail, view.root)
            gesto_widget_set_visible(detail, 1)
            gesto_widget_set_visible(overview, 0)
        }
    }

    /// Back to the list. The page is dropped after the current event: it may be the one that asked for it.
    private func closeProfile() {
        gesto_widget_set_visible(overview, 1)
        gesto_widget_set_visible(detail, 0)
        afterCurrentEvent { [unowned self] in
            gesto_box_remove_all(detail)
            openProfile = nil
        }
    }
}
#endif
