#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit
import GestoLinuxSystem

/// The "Apps" tab (issue #172): the app profiles with an on/off switch and a button back to the
/// original. Profiles are loaded once, like the daemon does: the user's own folder first, then the ones
/// that come with Gesto. Their gestures are shown, not edited (v1).
final class AppsPane {
    let root: Widget

    private let controller: SettingsController
    private let bases: [BundledProfileBase]
    private let list: Widget
    private var rows: [AppProfileRow] = []
    private var switches: [String: Widget] = [:]
    /// Set while a switch is updated from the settings, so its signal does not write the value back.
    private var isApplying = false
    private var isRebuildScheduled = false

    init(controller: SettingsController, userProfilesDirectory: String?, dataDirectory: String) {
        self.controller = controller
        var directories: [String] = []
        if let userProfilesDirectory { directories.append(userProfilesDirectory) }
        directories.append(dataDirectory + "/profiles")
        let files = DirectoryProfileStorage(directories: directories).loadProfileFiles()
        bases = ProfileCatalog.load(files, global: LinuxActionMap.defaults).catalog.profiles.map(BundledProfileBase.init)

        root = gesto_box_new(1, 8)
        gesto_widget_set_margins(root, 16)
        gesto_box_append(root, heading("Apps"))
        gesto_box_append(root, hint(Localization.text(de: "Diese Apps haben eigene Gesten. Die Kennung ist der Fensterklassenname der App.", en: "These apps have their own gestures. The identifier is the window class name of the app.")))
        list = gesto_box_new(1, 10)
        gesto_box_append(root, gesto_scrolled_new(list))
        let folder = userProfilesDirectory ?? "~/.config/gesto/profiles"
        gesto_box_append(root, hint(Localization.text(
            de: "Eigene Profile: JSON-Dateien in \(folder). Die Kennung einer App zeigt `gesto --print-active-app`. Dateien werden beim Start von Gesto gelesen.",
            en: "Custom profiles: JSON files in \(folder). `gesto --print-active-app` shows the identifier of an app. Files are read when Gesto starts."
        )))

        rebuild()
        controller.onChange { [unowned self] settings in self.settingsChanged(settings) }
    }

    // MARK: Updating

    private func currentRows(_ settings: GestoSettings) -> [AppProfileRow] {
        AppsPaneModel.rows(settings, bases: bases)
    }

    /// A switch that only flipped is updated in place; anything else rebuilds the list on the next main
    /// loop pass, never inside the signal of a row that is about to disappear.
    private func settingsChanged(_ settings: GestoSettings) {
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
            $0.identifier == $1.identifier && $0.hasChanges == $1.hasChanges && $0.entries == $1.entries
        }
    }

    private func rebuild() {
        isRebuildScheduled = false
        rows = currentRows(controller.settings)
        gesto_box_remove_all(list)
        switches = [:]
        if rows.isEmpty {
            gesto_box_append(list, hint(Localization.text(de: "Es wurden keine Profile gefunden.", en: "No profiles were found.")))
        }
        for row in rows {
            gesto_box_append(list, makeRow(row))
        }
    }

    private func makeRow(_ row: AppProfileRow) -> Widget {
        let box = gesto_box_new(1, 2)!
        let header = gesto_box_new(0, 12)!
        let name = gesto_label_new(row.identifier)!
        gesto_widget_add_class(name, "heading")
        gesto_widget_set_hexpand(name, 1)
        gesto_box_append(header, name)

        let toggle = gesto_switch_new()!
        gesto_switch_set_active(toggle, row.isEnabled ? 1 : 0)
        switches[row.identifier] = toggle
        gesto_box_append(header, toggle)
        if row.hasChanges {
            let reset = gesto_button_new("↺")!
            gesto_box_append(header, reset)
            onClicked(reset) { [unowned self] in
                guard let base = base(for: row) else { return }
                controller.change { $0.resetBundledProfile(base) }
            }
        }
        onSwitchChanged(toggle) { [unowned self] isOn in
            guard !isApplying, let base = base(for: row) else { return }
            controller.change { $0.setBundledProfileEnabled(isOn, base: base) }
        }
        gesto_box_append(box, header)
        gesto_box_append(box, hint(row.entries.map { "\($0.arrows) \($0.label)" }.joined(separator: "     ")))
        return box
    }

    private func base(for row: AppProfileRow) -> BundledProfileBase? {
        bases.first { $0.bundleIdentifier == row.identifier }
    }
}
#endif
