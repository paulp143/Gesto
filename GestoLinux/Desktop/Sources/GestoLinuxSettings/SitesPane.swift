#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit
import GestoLinuxSystem

/// The accessibility services of this account, over the session bus (issue #336). Only `IsEnabled` is set; the
/// value for a screen reader is read, never set.
private struct GtkAccessibilityBus: AccessibilityStatusBus {
    func isEnabled() -> Bool? {
        switch gesto_a11y_status_get() {
        case 1: true
        case 0: false
        default: nil
        }
    }

    func isScreenReaderRunning() -> Bool? {
        switch gesto_a11y_status_screen_reader_get() {
        case 1: true
        case 0: false
        default: nil
        }
    }

    func setEnabled(_ value: Bool) -> Bool {
        gesto_a11y_status_set(value ? 1 : 0) == 1
    }
}

/// The "Websites" tab (issue #336): the blocked websites as one list with a switch per row and a button to
/// remove it, below it a button to add a website. Layout only: the rows, texts and list changes come from
/// `SitesPaneModel`, the writes go through `SettingsController` (read-modify-write under the file lock).
/// `SettingsApp` builds it only while `SitesPaneModel.isTabVisible` is `true`. The switch at the top turns the
/// detection on: it needs the accessibility services, which the user is asked about first (`AccessibilitySwitch`).
final class SitesPane {
    let root: Widget
    /// The window the dialog sits on; set once the window exists.
    var parentWindow: Widget?

    private let controller: SettingsController
    private let environment: [String: String]
    private let detectionSwitch: Widget
    private let emptyListHint: Widget
    private let list: Widget
    private let message: Widget
    private var rows: [SitesPaneRow] = []
    private var switches: [BlockedSite: Widget] = [:]
    /// Set while a switch is updated from the settings, so its signal does not write the value back.
    private var isApplying = false
    private var isRebuildScheduled = false

    init(controller: SettingsController, environment: [String: String]) {
        self.controller = controller
        self.environment = environment
        root = gesto_box_new(1, 8)
        gesto_widget_set_margins(root, 16)
        gesto_box_append(root, heading(SitesPaneModel.tabTitle))
        gesto_box_append(root, hint(SitesPaneModel.intro))
        detectionSwitch = gesto_switch_new()
        gesto_switch_set_active(detectionSwitch, controller.settings.linuxSiteBlockingEnabled ? 1 : 0)
        gesto_box_append(root, settingsRow(SitesPaneModel.switchTitle, control: detectionSwitch))
        gesto_box_append(root, hint(SitesPaneModel.switchHint))
        gesto_box_append(root, hint(SitesPaneModel.browsersNote))
        emptyListHint = hint(SitesPaneModel.emptyListHint)
        gesto_box_append(root, emptyListHint)
        list = gesto_box_new(1, 6)
        gesto_box_append(root, gesto_scrolled_new(list))
        message = hint("")
        gesto_widget_set_visible(message, 0)
        gesto_box_append(root, message)
        let addButton = gesto_button_new("\(SitesPaneModel.addTitle)…")!
        gesto_box_append(root, addButton)
        gesto_box_append(root, hint(SitesPaneModel.footer))

        onClicked(addButton) { [unowned self] in self.addSite() }
        onSwitchChanged(detectionSwitch) { [unowned self] isOn in
            guard !isApplying else { return }
            show(nil)
            if isOn { turnDetectionOn() } else { turnDetectionOff() }
        }
        rebuild()
        updateEmptyHint(controller.settings)
        controller.onChange { [unowned self] settings in self.settingsChanged(settings) }
        if controller.settings.linuxSiteBlockingEnabled {
            afterCurrentEvent { [unowned self] in self.checkServices() }
        }
    }

    // MARK: The switch (accessibility services)

    private var statusBus: some AccessibilityStatusBus { GtkAccessibilityBus() }
    private var stateFile: AccessibilityStateFile {
        // Without a config folder the file cannot be made, which turns the switch down with a message.
        AccessibilityStateFile(path: LinuxPaths.accessibilityStateFile(environment: environment) ?? "")
    }

    /// The switch goes back to what the settings say, without writing anything.
    private func revertSwitch() {
        isApplying = true
        gesto_switch_set_active(detectionSwitch, controller.settings.linuxSiteBlockingEnabled ? 1 : 0)
        isApplying = false
    }

    /// Turning on needs the accessibility services. If they are off the user is asked first; only a yes writes the
    /// state file and then the value, and only then the setting goes on. Until then the switch stays off.
    private func turnDetectionOn() {
        switch AccessibilitySwitch.prepare(bus: statusBus) {
        case .alreadyOn:
            if !controller.change({ $0.linuxSiteBlockingEnabled = true }) {
                revertSwitch()
                show(SitesPaneModel.saveFailedMessage)
            }
        case .unavailable:
            revertSwitch()
            show(SitesPaneModel.accessibilityUnavailableMessage)
        case .needsConfirmation:
            revertSwitch()
            guard let parent = parentWindow else { return }
            QuestionDialog.present(
                parent: parent,
                title: SitesPaneModel.confirmationTitle,
                message: SitesPaneModel.confirmationMessage,
                actionTitle: SitesPaneModel.confirmationAction
            ) { [unowned self] in finishTurningOn() }
        }
    }

    private func finishTurningOn() {
        switch AccessibilitySwitch.enable(bus: statusBus, store: stateFile) {
        case .enabled, .wasAlreadyOn:
            if controller.change({ $0.linuxSiteBlockingEnabled = true }) {
                show(SitesPaneModel.restartBrowserMessage)
            } else {
                // The setting could not be saved: the services go back as they were.
                let reset = AccessibilitySwitch.resetIfOurs(bus: statusBus, store: stateFile)
                revertSwitch()
                show(reset == .failed ? SitesPaneModel.resetFailedMessage : SitesPaneModel.saveFailedMessage)
            }
        case .failed:
            show(SitesPaneModel.enableFailedMessage)
        }
    }

    /// Turning off: the setting first, then the services, but only if Gesto switched them on.
    private func turnDetectionOff() {
        guard controller.change({ $0.linuxSiteBlockingEnabled = false }) else {
            revertSwitch()
            return show(SitesPaneModel.saveFailedMessage)
        }
        if AccessibilitySwitch.resetIfOurs(bus: statusBus, store: stateFile) == .failed {
            show(SitesPaneModel.resetFailedMessage)
        }
    }

    /// Once, when the tab is built with the switch on: the services may have been turned off by someone else or by a
    /// new session. Only a hint; nothing is changed, and the question is not asked again by itself. The call waits up
    /// to 3 seconds, so it runs after the window is up. Limit (O5, left as it is): it is a synchronous call on the
    /// main loop, as the calls of a click are.
    private func checkServices() {
        guard controller.settings.linuxSiteBlockingEnabled, statusBus.isEnabled() == false else { return }
        show(SitesPaneModel.servicesOffMessage)
    }

    private func updateEmptyHint(_ settings: GestoSettings) {
        let isEmpty = !settings.blockedSites.contains { !$0.isPaused }
        gesto_widget_set_visible(emptyListHint, settings.linuxSiteBlockingEnabled && isEmpty ? 1 : 0)
    }

    // MARK: Updating

    /// The settings changed, here or elsewhere. A switch that only flipped is updated in place; any other
    /// change of the rows rebuilds the list on the next main loop pass (never inside the signal of a row
    /// that is about to disappear).
    private func settingsChanged(_ settings: GestoSettings) {
        isApplying = true
        gesto_switch_set_active(detectionSwitch, settings.linuxSiteBlockingEnabled ? 1 : 0)
        isApplying = false
        updateEmptyHint(settings)
        let next = SitesPaneModel.rows(settings)
        guard next != rows else { return }
        if next.map(\.site) == rows.map(\.site) {
            rows = next
            isApplying = true
            for row in next {
                if let toggle = switches[row.site] { gesto_switch_set_active(toggle, row.isBlocked ? 1 : 0) }
            }
            isApplying = false
        } else if !isRebuildScheduled {
            isRebuildScheduled = true
            afterCurrentEvent { [unowned self] in self.rebuild() }
        }
    }

    private func rebuild() {
        isRebuildScheduled = false
        rows = SitesPaneModel.rows(controller.settings)
        gesto_box_remove_all(list)
        switches = [:]
        if rows.isEmpty { gesto_box_append(list, hint(SitesPaneModel.emptyText)) }
        for row in rows {
            gesto_box_append(list, makeRow(row))
        }
    }

    private func makeRow(_ row: SitesPaneRow) -> Widget {
        let box = gesto_box_new(0, 8)!
        let toggle = gesto_switch_new()!
        gesto_switch_set_active(toggle, row.isBlocked ? 1 : 0)
        onSwitchChanged(toggle) { [unowned self] isOn in
            guard !isApplying else { return }
            show(nil)
            if !controller.change({ SitesPaneModel.setBlocked(&$0, site: row.site, isOn) }) { saveFailed() }
        }
        switches[row.site] = toggle
        gesto_box_append(box, toggle)

        let texts = gesto_box_new(1, 2)!
        gesto_widget_set_hexpand(texts, 1)
        let title = gesto_label_new(row.title)!
        gesto_label_set_single_line(title)
        gesto_box_append(texts, title)
        gesto_box_append(texts, hint(row.detail))
        gesto_box_append(box, texts)

        let remove = gesto_button_new(Localization.text(de: "Entfernen", en: "Remove"))!
        onClicked(remove) { [unowned self] in
            show(nil)
            if !controller.change({ SitesPaneModel.remove(&$0, site: row.site) }) { saveFailed() }
        }
        gesto_box_append(box, remove)
        return box
    }

    /// A change of a row could not be saved: the message says so, and the list is drawn again from the settings,
    /// which did not change, so no switch shows a value that is not stored. Never inside the signal of a row.
    private func saveFailed() {
        show(SitesPaneModel.saveFailedMessage)
        afterCurrentEvent { [unowned self] in self.rebuild() }
    }

    /// Shows what the last change did, or nothing.
    private func show(_ text: String?) {
        gesto_label_set_text(message, text ?? "")
        gesto_widget_set_visible(message, text == nil ? 0 : 1)
    }

    // MARK: Adding

    private func addSite() {
        guard let parent = parentWindow else { return }
        show(nil)
        SiteEntryDialog.present(parent: parent) { [unowned self] input in
            var result = SitesPaneAddResult.rejected(SitesPaneModel.saveFailedMessage)
            guard controller.change({ result = SitesPaneModel.add(input, to: &$0) }) else {
                return SitesPaneModel.saveFailedMessage
            }
            switch result {
            case .done(let text):
                show(text)
                return nil
            case .rejected(let text):
                return text
            }
        }
    }
}

/// The dialog that asks for a domain or link. "Hinzufügen" (also Enter in the field) asks `apply`; a refusal
/// shows its message in the dialog, which stays open. "Abbrechen" and closing the window change nothing.
///
/// The dialog owns itself: the button callbacks hold it, and GTK releases them when the window is gone.
private final class SiteEntryDialog {
    private let window: Widget
    private let entry: Widget
    private let message: Widget
    private let apply: (String) -> String?

    /// `apply` gets the entered text and returns the message to show, or `nil` when it was taken,
    /// which closes the dialog.
    static func present(parent: Widget, apply: @escaping (String) -> String?) {
        _ = SiteEntryDialog(parent: parent, apply: apply)
    }

    private init(parent: Widget, apply: @escaping (String) -> String?) {
        // Every stored property first: the click handlers below capture `self`.
        self.apply = apply
        window = gesto_dialog_window_new(parent, SitesPaneModel.dialogTitle, 460, 220)
        entry = gesto_entry_new(SitesPaneModel.inputPlaceholder)
        message = hint("")

        let content = gesto_box_new(1, 12)!
        gesto_widget_set_margins(content, 16)
        gesto_box_append(content, heading(SitesPaneModel.dialogTitle))
        gesto_box_append(content, hint(SitesPaneModel.dialogMessage))
        gesto_box_append(content, entry)
        gesto_widget_set_visible(message, 0)
        gesto_box_append(content, message)

        let actions = gesto_box_new(0, 6)!
        let cancel = gesto_button_new(Localization.text(de: "Abbrechen", en: "Cancel"))!
        let add = gesto_button_new(Localization.text(de: "Hinzufügen", en: "Add"))!
        onClicked(cancel) { [self] in gesto_window_close(window) }
        onClicked(add) { [self] in
            let input = gesto_entry_get_text(entry).map { String(cString: $0) } ?? ""
            if let text = self.apply(input) {
                gesto_label_set_text(message, text)
                gesto_widget_set_visible(message, 1)
            } else {
                gesto_window_close(window)
            }
        }
        gesto_box_append(actions, cancel)
        gesto_box_append(actions, add)
        gesto_window_set_default_button(window, add)
        gesto_box_append(content, actions)

        gesto_window_set_child(window, content)
        gesto_window_present(window)
    }
}
#endif
