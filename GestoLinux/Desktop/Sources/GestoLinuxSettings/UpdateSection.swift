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
    /// Called whenever a downloaded update waits for the confirmation, so the window shows this tab with the dialog.
    var onConfirmationNeeded: (() -> Void)?
    /// The settings window; the confirmation dialog sits on it. Set once the window exists.
    var parentWindow: Widget?

    private let controller: SettingsController
    private let client: UpdateClient
    private let toggle: Widget
    private let checkNowButton: Widget
    private let statusLabel: Widget
    private let blockedLabel: Widget
    private let commandLabel: Widget
    private let linkButton: Widget
    private let failureLabel: Widget
    private let installRow: Widget
    private let installButton: Widget
    private let cancelButton: Widget
    private let progressBar: Widget
    private let progressLabel: Widget
    private var connection: LinuxUpdateConnection = .unavailable
    private var hasAnnouncedUpdate = false
    /// The version whose confirmation dialog is open or was answered, so it opens once per version.
    private var confirmedVersion: String?
    private var openDialog: ConfirmationDialog?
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
        installRow = gesto_box_new(0, 6)
        installButton = gesto_button_new(LinuxUpdatePaneModel.installTitle)
        cancelButton = gesto_button_new(LinuxUpdatePaneModel.cancelTitle)
        gesto_box_append(installRow, installButton)
        gesto_box_append(installRow, cancelButton)
        gesto_box_append(root, installRow)
        progressLabel = gesto_label_new("")
        gesto_label_set_wrap(progressLabel, 1)
        gesto_box_append(root, progressLabel)
        progressBar = gesto_progress_new()
        gesto_box_append(root, progressBar)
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
        onClicked(installButton) { [unowned self] in
            client.connectIfNeeded()
            client.send(.install)
        }
        onClicked(cancelButton) { [unowned self] in client.send(.cancel) }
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
        var offersInstall = false
        var progress: (text: String, fraction: Double?, canCancel: Bool)?
        switch presentation.installRow {
        case .hidden:
            break
        case .offer:
            offersInstall = true
        case .progress(let text, let fraction, let canCancel):
            progress = (text, fraction, canCancel)
        case .blocked(let text, let aptCommand):
            blockedText = text
            command = aptCommand
        }
        show(blockedLabel, blockedText)
        show(commandLabel, command)
        showInstallRow(offersInstall: offersInstall, progress: progress)
        showConfirmation(version: presentation.confirmationVersion)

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

    /// "Jetzt installieren" for an offered update; while an install runs its status line, the bar and "Abbrechen".
    /// The bar is set only when a status arrives: no timer moves it in between.
    private func showInstallRow(offersInstall: Bool, progress: (text: String, fraction: Double?, canCancel: Bool)?) {
        gesto_widget_set_visible(installButton, offersInstall ? 1 : 0)
        gesto_widget_set_visible(cancelButton, progress == nil ? 0 : 1)
        gesto_widget_set_visible(installRow, offersInstall || progress != nil ? 1 : 0)
        show(progressLabel, progress?.text)
        gesto_widget_set_visible(progressBar, progress == nil ? 0 : 1)
        if let progress {
            gesto_widget_set_sensitive(cancelButton, progress.canCancel ? 1 : 0)
            gesto_progress_set_fraction(progressBar, progress.fraction ?? -1)
        }
    }

    /// Opens the confirmation dialog once per version that waits for it. Closing it any other way than with the
    /// install button cancels the update and removes what was downloaded.
    private func showConfirmation(version: String?) {
        guard let version else {
            confirmedVersion = nil
            openDialog?.dismiss()
            openDialog = nil
            return
        }
        guard version != confirmedVersion, let parentWindow else { return }
        confirmedVersion = version
        onConfirmationNeeded?()
        openDialog = ConfirmationDialog(
            parent: parentWindow,
            version: version,
            confirm: { [unowned self] in client.send(.confirm) },
            cancel: { [unowned self] in client.send(.cancel) },
            finished: { [unowned self] in openDialog = nil }
        )
    }

    /// Shows `text` in `label`, or hides the label for `nil`.
    private func show(_ label: Widget, _ text: String?) {
        gesto_label_set_text(label, text ?? "")
        gesto_widget_set_visible(label, text == nil ? 0 : 1)
    }
}
#endif
