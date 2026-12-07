#if os(Linux)
import CGestoGtk
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// The "Updates" section of the "Allgemein" tab (issue #208): the switch for the opt-in check, "Jetzt prüfen", what
/// was found and, for an install that cannot update itself, the reason with the `apt` command or the release page.
/// What each widget shows is decided by `LinuxUpdatePaneModel`; this class only puts it on the widgets.
final class UpdateSection {
    let root: Widget
    /// Called once, the first time an update is shown, so the window can open on this tab.
    var onUpdateFound: (() -> Void)?

    private let controller: SettingsController
    private let client: UpdateClient
    private let toggle: Widget
    private let checkNowButton: Widget
    private let statusLabel: Widget
    private let blockedLabel: Widget
    private let commandLabel: Widget
    private let linkButton: Widget
    private let failureLabel: Widget
    private var connection: LinuxUpdateConnection = .unavailable
    private var hasAnnouncedUpdate = false
    /// Set while the widgets are updated from the settings, so their signals do not write the values back.
    private var isApplying = false

    /// `socketPath` is the update hub's socket (`LinuxPaths.updateSocket`), or `nil` without a runtime directory.
    init(controller: SettingsController, socketPath: String?) {
        self.controller = controller
        // The client calls back into this object, which does not exist yet: the box is filled right after `init`.
        let holder = StatusHolder()
        client = UpdateClient(socketPath: socketPath) { connection in holder.handler?(connection) }

        root = gesto_box_new(1, 12)
        gesto_box_append(root, heading(LinuxUpdatePaneModel.sectionTitle))
        toggle = gesto_switch_new()
        gesto_box_append(root, settingsRow(LinuxUpdatePaneModel.toggleTitle, control: toggle))
        gesto_box_append(root, hint(LinuxUpdatePaneModel.toggleHint))
        checkNowButton = gesto_button_new(LinuxUpdatePaneModel.checkNowTitle)
        gesto_box_append(root, checkNowButton)
        statusLabel = gesto_label_new("")
        gesto_label_set_wrap(statusLabel, 1)
        gesto_box_append(root, statusLabel)
        blockedLabel = gesto_label_new("")
        gesto_label_set_wrap(blockedLabel, 1)
        gesto_box_append(root, blockedLabel)
        // The page comes before the command: the command installs the package that is downloaded from the page.
        linkButton = gesto_link_button_new("https://github.com/", LinuxUpdatePaneModel.openPageTitle)
        gesto_box_append(root, linkButton)
        commandLabel = gesto_label_new("")
        gesto_label_set_selectable(commandLabel, 1)
        gesto_label_set_wrap(commandLabel, 1)
        gesto_box_append(root, commandLabel)
        failureLabel = gesto_label_new("")
        gesto_label_set_wrap(failureLabel, 1)
        gesto_box_append(root, failureLabel)

        holder.handler = { [unowned self] connection in
            self.connection = connection
            refresh()
        }
        onSwitchChanged(toggle) { [unowned self] isOn in
            guard !isApplying else { return }
            controller.change { $0.checksForUpdates = isOn }
            // A window that opened before the agent was up connects now.
            client.connectIfNeeded()
        }
        onClicked(checkNowButton) { [unowned self] in
            client.connectIfNeeded()
            client.send(.checkNow)
        }
        controller.onChange { [unowned self] _ in refresh() }
        client.connectIfNeeded()
        refresh()
    }

    private final class StatusHolder {
        var handler: ((LinuxUpdateConnection) -> Void)?
    }

    /// Puts the settings and the latest status on the widgets without writing anything back.
    private func refresh() {
        let enabled = controller.settings.checksForUpdates
        let presentation = LinuxUpdatePaneModel.presentation(settingEnabled: enabled, connection: connection)

        isApplying = true
        gesto_switch_set_active(toggle, enabled ? 1 : 0)
        isApplying = false

        gesto_widget_set_sensitive(checkNowButton, presentation.isCheckNowEnabled ? 1 : 0)
        show(statusLabel, presentation.statusText)
        show(failureLabel, presentation.failureText)

        var blockedText: String?
        var command: String?
        // The install and progress rows arrive with the self-install; until then no release offers them.
        if case .blocked(let text, let aptCommand) = presentation.installRow {
            blockedText = text
            command = aptCommand
        }
        show(blockedLabel, blockedText)
        show(commandLabel, command)

        if let version = presentation.releasePageVersion,
           let release = ReleaseVersion(version),
           let url = ReleaseFeed.pageURL(for: release) {
            gesto_link_button_set_uri(linkButton, url.absoluteString)
            gesto_widget_set_visible(linkButton, 1)
            if !hasAnnouncedUpdate {
                hasAnnouncedUpdate = true
                onUpdateFound?()
            }
        } else {
            gesto_widget_set_visible(linkButton, 0)
        }
    }

    /// Shows `text` in `label`, or hides the label for `nil`.
    private func show(_ label: Widget, _ text: String?) {
        gesto_label_set_text(label, text ?? "")
        gesto_widget_set_visible(label, text == nil ? 0 : 1)
    }
}
#endif
