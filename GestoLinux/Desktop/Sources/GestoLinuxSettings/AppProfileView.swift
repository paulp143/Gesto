#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit

/// The editing page of one app profile inside the "Apps" tab (issue #346): its gestures with the same list and
/// dialog as the "Gesten" tab, the on/off switch of a bundled profile, reset and delete.
final class AppProfileView {
    let root: Widget
    let identifier: String

    private let controller: SettingsController
    private let bases: [BundledProfileBase]
    private var scope: GestureScope
    private let parent: () -> Widget?
    /// The profile is gone: deleted here or elsewhere.
    private let close: () -> Void
    /// Builds the page again: its scope changed, e.g. the profile was marked as a browser.
    private let reload: () -> Void
    private let caption: Widget
    private let toggle: Widget
    private let browserToggle: Widget
    private let resetButton: Widget
    private var list: GestureListView!
    private var row: AppProfileRow
    private var isApplying = false

    /// `nil` if the profile does not exist (any more).
    init?(identifier: String, controller: SettingsController, bases: [BundledProfileBase],
          note: String? = nil, parent: @escaping () -> Widget?, close: @escaping () -> Void,
          reload: @escaping () -> Void) {
        guard let scope = AppsPaneModel.scope(for: identifier, settings: controller.settings, bases: bases),
              let row = AppsPaneModel.rows(controller.settings, bases: bases).first(where: { $0.identifier == identifier })
        else { return nil }
        self.identifier = identifier
        self.controller = controller
        self.bases = bases
        self.scope = scope
        self.parent = parent
        self.close = close
        self.reload = reload
        self.row = row
        root = gesto_box_new(1, 8)
        caption = hint("")
        toggle = gesto_switch_new()
        browserToggle = gesto_switch_new()
        resetButton = gesto_button_new(Localization.text(de: "Auf Standard zurücksetzen", en: "Reset to Default"))

        let back = gesto_button_new(Localization.text(de: "‹ Alle Apps", en: "‹ All Apps"))!
        gesto_box_append(root, back)
        gesto_box_append(root, heading(row.name))
        gesto_box_append(root, hint(row.identifier))
        if let note { gesto_box_append(root, hint(note)) }
        gesto_box_append(root, caption)
        if !row.isOwn {
            gesto_box_append(root, settingsRow(Localization.text(de: "Profil aktiv", en: "Profile enabled"), control: toggle))
        } else {
            gesto_box_append(root, settingsRow(Localization.text(de: "Als Browser behandeln", en: "Treat as Browser"), control: browserToggle))
            gesto_box_append(root, hint(Localization.text(
                de: "Die Browser-Gesten gelten auch in dieser App. Eigene Gesten haben Vorrang.",
                en: "The browser gestures apply in this app too. Your own gestures take precedence."
            )))
        }
        let add = gesto_button_new(Localization.text(de: "Geste hinzufügen …", en: "Add Gesture …"))!
        gesto_box_append(root, add)
        let listBox = gesto_box_new(1, 6)!
        gesto_box_append(root, gesto_scrolled_new(listBox))

        let actions = gesto_box_new(0, 6)!
        if !row.isOwn { gesto_box_append(actions, resetButton) }
        let delete = gesto_button_new(Localization.text(de: "Profil löschen …", en: "Delete Profile …"))!
        gesto_box_append(actions, delete)
        gesto_box_append(root, actions)

        if !row.isStorable {
            gesto_box_append(root, hint(GestureScope.notStorableMessage))
            for control in [add, delete, resetButton, toggle, browserToggle] { gesto_widget_set_sensitive(control, 0) }
        }

        list = GestureListView(scope: scope, controller: controller) { [unowned self] gestureRow in
            openEditor(.change(gestureRow.gesture))
        }
        gesto_box_append(listBox, list.root)

        // After every stored property is set: the handlers capture `self`.
        onClicked(back) { [unowned self] in self.close() }
        onClicked(add) { [unowned self] in openEditor(.add) }
        onClicked(resetButton) { [unowned self] in askReset() }
        onClicked(delete) { [unowned self] in askDelete() }
        onSwitchChanged(toggle) { [unowned self] isOn in
            guard !isApplying, let base = bases.first(where: { $0.bundleIdentifier == identifier }) else { return }
            controller.change { $0.setBundledProfileEnabled(isOn, base: base) }
        }
        onSwitchChanged(browserToggle) { [unowned self] isOn in
            guard !isApplying else { return }
            // A refused save leaves the stored mark as it was: the switch then returns to it below.
            _ = controller.change { _ = AppsPaneModel.setIsBrowser(isOn, identifier, in: &$0) }
            update()
        }
        update()
    }

    /// Shows the profile as the settings have it now; closes the page if it is gone.
    func update() {
        guard let next = AppsPaneModel.rows(controller.settings, bases: bases).first(where: { $0.identifier == identifier })
        else { return self.close() }
        if let nextScope = AppsPaneModel.scope(for: identifier, settings: controller.settings, bases: bases), nextScope != scope {
            return reload()
        }
        row = next
        isApplying = true
        gesto_switch_set_active(toggle, next.isEnabled ? 1 : 0)
        gesto_switch_set_active(browserToggle, next.isBrowser ? 1 : 0)
        isApplying = false
        let differs = next.isCustomized
        gesto_label_set_text(caption, differs
            ? Localization.text(de: "Gegenüber dem Standard geändert", en: "Changed from the default") : "")
        gesto_widget_set_visible(caption, differs ? 1 : 0)
        gesto_widget_set_sensitive(resetButton, next.canReset && next.isStorable ? 1 : 0)
        list.update(scope.rows(controller.settings))
    }

    private func openEditor(_ mode: GestureEditorModel.Mode) {
        guard let window = parent() else { return }
        GestureEditor.present(parent: window, scope: scope, mode: mode, controller: controller)
    }

    private func askReset() {
        guard let window = parent() else { return }
        QuestionDialog.present(
            parent: window,
            title: Localization.text(de: "Profil „\(row.name)“ auf Standard zurücksetzen?", en: "Reset profile “\(row.name)” to default?"),
            message: Localization.text(
                de: "Alle geänderten, hinzugefügten und entfernten Gesten dieses Profils gehen verloren. Das Profil wird wieder eingeschaltet.",
                en: "All changed, added and removed gestures of this profile will be lost. The profile is turned on again."
            ),
            actionTitle: Localization.text(de: "Zurücksetzen", en: "Reset")
        ) { [controller, identifier, bases] in
            controller.change { AppsPaneModel.reset(identifier, bases: bases, in: &$0) }
        }
    }

    private func askDelete() {
        guard let window = parent() else { return }
        QuestionDialog.present(
            parent: window,
            title: Localization.text(de: "Profil „\(row.name)“ löschen?", en: "Delete profile “\(row.name)”?"),
            message: Localization.text(
                de: "Die Gesten dieses Profils gehen verloren. In \(row.name) gelten danach wieder die globalen Gesten.",
                en: "The gestures of this profile will be lost. In \(row.name), the global gestures apply again afterwards."
            ),
            actionTitle: Localization.text(de: "Löschen", en: "Delete")
        ) { [controller, identifier, bases] in
            controller.change { AppsPaneModel.delete(identifier, bases: bases, in: &$0) }
        }
    }
}
#endif
