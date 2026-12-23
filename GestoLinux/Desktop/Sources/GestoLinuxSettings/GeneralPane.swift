#if os(Linux)
import CGestoGtk
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit
import GestoLinuxSystem

/// The "Allgemein" tab (issue #172): pausing, the help bar, the daemon status and start button (issue #252),
/// autostart, the input rights and a hint for Wayland sessions. The opt-in update check has its own section (issue #208).
final class GeneralPane {
    let root: Widget
    /// The update section; `SettingsApp` reacts when it finds an update (issue #208).
    let updateSection: UpdateSection
    /// The GNOME Shell extension, only in a GNOME Wayland session.
    let gnomeSection: GnomeSection?

    private let controller: SettingsController
    private let autostart: AutostartFile?
    private let executablePath: String
    private let gesturesSwitch: Widget
    /// The trigger choice and recorder (issue #282).
    private let triggerSection: TriggerSection
    private let helpBarSwitch: Widget
    private let helpBarDuration: Widget
    private let autostartSwitch: Widget
    private let accessLabel: Widget
    private let setupButton: Widget
    private let setupHint: Widget
    /// The terminal alternative to the button; only useful while the rights are missing.
    private let terminalHint: Widget
    private let terminalCommand: Widget
    /// The daemon of this install, the sibling `gesto` of the settings program (issue #252).
    private let daemonExecutable: String
    /// The daemon's instance lock file, or `nil` without a runtime or config folder.
    private let daemonLockFile: String?
    private let daemonStatusLabel: Widget
    private let startButton: Widget
    private let daemonHint: Widget
    private var isStartingDaemon = false
    /// The language section (issue #262): the choice, the restart hint, the button and the failure text.
    private var languageModel: LanguagePaneModel
    private let languageDropdown: Widget
    private let languageHint: Widget
    private let languageRestartButton: Widget
    private let languageFailedLabel: Widget
    /// Set while the widgets are updated from the settings, so their signals do not write the values back.
    private var isApplying = false

    init(
        controller: SettingsController, environment: [String: String], executablePath: String,
        launchLanguage: LanguagePreference
    ) {
        self.controller = controller
        languageModel = LanguagePaneModel(launchPreference: launchLanguage, preference: controller.settings.languagePreference)
        self.executablePath = executablePath
        let daemon = LinuxPaths.sibling("gesto", ofExecutable: executablePath)
        daemonExecutable = daemon
        daemonLockFile = LinuxPaths.runtimeLockFile(environment: environment)
        autostart = LinuxPaths.autostartFile(environment: environment).map {
            AutostartFile(path: $0, executablePath: daemon)
        }

        // Scrollable: the tallest page sets the smallest height of the window, which would not fit a small screen.
        let content = gesto_box_new(1, 12)!
        root = gesto_scrolled_new(content)!
        gesto_widget_set_margins(content, 16)

        gesto_box_append(content, heading(LanguageSettingsTexts.sectionTitle))
        languageDropdown = Self.makeLanguageDropdown(languageModel.optionTitles)
        gesto_box_append(content, languageDropdown)
        languageHint = hint(LanguageSettingsTexts.restartHint)
        gesto_box_append(content, languageHint)
        languageRestartButton = gesto_button_new(LanguageSettingsTexts.restartButton)
        gesto_box_append(content, languageRestartButton)
        languageFailedLabel = hint(LanguageSettingsTexts.restartFailed)
        gesto_box_append(content, languageFailedLabel)
        gesto_widget_set_visible(languageFailedLabel, 0)

        gesto_box_append(content, heading(Localization.text(de: "Gesten", en: "Gestures")))
        gesturesSwitch = gesto_switch_new()
        gesto_box_append(content, settingsRow(Localization.text(de: "Gesten aktiv", en: "Gestures active"), control: gesturesSwitch))
        triggerSection = TriggerSection(controller: controller, surface: content, environment: environment)
        gesto_box_append(content, triggerSection.root)

        gesto_box_append(content, heading(Localization.text(de: "Hilfeleiste", en: "Help Bar")))
        helpBarSwitch = gesto_switch_new()
        gesto_box_append(content, settingsRow(Localization.text(de: "Beim App-Wechsel anzeigen", en: "Show when switching apps"), control: helpBarSwitch))
        helpBarDuration = gesto_spin_new(
            Int32(GestoSettings.helpBarDurationRange.lowerBound),
            Int32(GestoSettings.helpBarDurationRange.upperBound)
        )
        gesto_box_append(content, settingsRow(Localization.text(de: "Dauer in Sekunden", en: "Duration in seconds"), control: helpBarDuration))

        gesto_box_append(content, heading("Start"))
        daemonStatusLabel = gesto_label_new("")
        startButton = gesto_button_new(DaemonStatusModel.startButtonTitle)
        let daemonRow = gesto_box_new(0, 12)
        gesto_box_append(daemonRow, daemonStatusLabel)
        gesto_box_append(daemonRow, startButton)
        gesto_box_append(content, daemonRow)
        daemonHint = hint("")
        gesto_widget_set_visible(daemonHint, 0)
        gesto_box_append(content, daemonHint)
        autostartSwitch = gesto_switch_new()
        gesto_box_append(content, settingsRow(Localization.text(de: "Beim Anmelden starten", en: "Start at login"), control: autostartSwitch))

        updateSection = UpdateSection(controller: controller, socketPath: LinuxPaths.updateSocket(environment: environment))
        gesto_box_append(content, updateSection.root)

        gesto_box_append(content, heading(Localization.text(de: "Zugriff", en: "Access")))
        accessLabel = gesto_label_new("")
        gesto_label_set_wrap(accessLabel, 1)
        gesto_box_append(content, accessLabel)
        setupButton = gesto_button_new(Localization.text(de: "Einrichten…", en: "Set Up…"))
        gesto_box_append(content, setupButton)
        setupHint = hint("")
        gesto_widget_set_visible(setupHint, 0)
        gesto_box_append(content, setupHint)
        terminalCommand = gesto_label_new(LinuxAccessSetup.terminalCommand(executablePath: executablePath))
        gesto_label_set_selectable(terminalCommand, 1)
        gesto_label_set_wrap(terminalCommand, 1)
        terminalHint = hint(Localization.text(de: "Oder im Terminal:", en: "Or in a terminal:"))
        gesto_box_append(content, terminalHint)
        gesto_box_append(content, terminalCommand)

        let session = LinuxSession(environment: environment)
        gnomeSection = session == .gnomeWayland
            ? GnomeSection(environment: environment, executablePath: executablePath) : nil
        if let gnomeSection {
            gesto_box_append(content, gnomeSection.root)
        } else if session.isWayland {
            gesto_box_append(content, heading(Localization.text(de: "Sitzung", en: "Session")))
            gesto_box_append(content, hint(
                Localization.text(
                    de: "Wayland: Gesten wirken in allen Apps gleich. App-Profile, HUD und Hilfeleiste gibt es nur unter X11 oder mit GNOME.",
                    en: "Wayland: gestures work the same in all apps. App profiles, HUD and help bar need X11 or GNOME."
                )
            ))
        }

        connectSignals()
        apply(controller.settings)
        showLanguageState()
        controller.onChange { [unowned self] settings in self.apply(settings) }
        refreshAccess()
        refreshDaemonStatus()
        // udev applies the ACLs to the device nodes when the setup ran: that is when the state may change.
        _ = InotifyListener(watches: [
            ("/dev/input", UInt32(IN_ATTRIB | IN_CREATE)),
            ("/etc/udev/rules.d", UInt32(IN_CREATE | IN_MOVED_TO | IN_CLOSE_WRITE | IN_DELETE)),
            ("/dev/uinput", UInt32(IN_ATTRIB)),
            ("/dev", UInt32(IN_CREATE)),
        ]) { [unowned self] _ in self.refreshAccess() }
    }

    /// What the GNOME extension's state means for this pane.
    func gnomeStateChanged(_ state: GnomeExtensionState?) {
        triggerSection.gnomeStateChanged(state)
    }

    /// Whether the settings window should open on this tab: the rights are missing.
    var needsAttention: Bool {
        LinuxAccessState(SystemAccess.facts()) != .granted
    }

    private func connectSignals() {
        onSwitchChanged(gesturesSwitch) { [unowned self] isOn in
            guard !isApplying else { return }
            controller.change { $0.gesturesEnabled = isOn }
        }
        onSwitchChanged(helpBarSwitch) { [unowned self] isOn in
            guard !isApplying else { return }
            controller.change { $0.showsHelpBarOnActivation = isOn }
        }
        onSpinChanged(helpBarDuration) { [unowned self] seconds in
            guard !isApplying else { return }
            controller.change { $0.setHelpBarDuration(seconds: seconds) }
        }
        onSwitchChanged(autostartSwitch) { [unowned self] isOn in
            guard !isApplying, let autostart else { return }
            if !autostart.setEnabled(isOn) {
                // Not written (a foreign file is in the way, or the folder is read-only): show the truth.
                showSetupHint(Localization.text(de: "Der Autostart konnte nicht geändert werden.", en: "Autostart could not be changed."))
                setSwitch(autostartSwitch, autostart.isEnabled)
            }
        }
        onClicked(setupButton) { [unowned self] in runSetup() }
        onClicked(startButton) { [unowned self] in startDaemon() }
        onDropdownSelected(languageDropdown) { [unowned self] index in
            guard !isApplying, let preference = LanguagePaneModel.preference(at: index) else { return }
            controller.change { $0.languagePreference = preference }
            languageModel.preference = preference
            showLanguageState()
        }
        onClicked(languageRestartButton) { [unowned self] in restartForLanguage() }
    }

    // MARK: Language (issue #262)

    /// The drop-down texts are copied by GTK, so the copies are freed here.
    private static func makeLanguageDropdown(_ titles: [String]) -> Widget {
        let copies: [UnsafeMutablePointer<CChar>?] = titles.map { strdup($0) }
        defer { copies.forEach { free($0) } }
        let pointers: [UnsafePointer<CChar>?] = copies.map { $0.map { UnsafePointer($0) } }
        return gesto_dropdown_new(pointers, Int32(pointers.count))!
    }

    /// Selects the stored choice and shows the restart hint and button only when the choice differs from this run.
    private func showLanguageState() {
        isApplying = true
        gesto_dropdown_set_selected(languageDropdown, Int32(languageModel.selectedIndex))
        isApplying = false
        gesto_widget_set_visible(languageHint, languageModel.needsRestart ? 1 : 0)
        gesto_widget_set_visible(languageRestartButton, languageModel.needsRestart ? 1 : 0)
        if !languageModel.needsRestart { gesto_widget_set_visible(languageFailedLabel, 0) }
    }

    /// Ends the running daemon and starts it again, then restarts this window. Without a lock file path there is
    /// nothing to look for, so only the window restarts. The daemon is signalled only after /proc/<pid>/exe
    /// proved that the pid from /proc/locks is this install's `gesto`.
    private func restartForLanguage() {
        gesto_widget_set_visible(languageFailedLabel, 0)
        if let daemonLockFile {
            let outcome = LanguageRestart.restartDaemon(lockFile: daemonLockFile, daemonExecutable: daemonExecutable)
            if outcome == .failed {
                gesto_widget_set_visible(languageFailedLabel, 1)
                return
            }
        }
        // Only returns when the window could not be started again.
        LanguageRestart.reexecSettings(executablePath: executablePath)
        gesto_widget_set_visible(languageFailedLabel, 1)
    }

    // MARK: Daemon status (issue #252)

    /// Probes the daemon lock and updates the status row. Called when the settings window gains focus, after a
    /// start, and when a start ends. The probe reads /proc/locks only, it does not poll.
    func refreshDaemonStatus() {
        let status = DaemonLockProbe.status(lockFile: daemonLockFile)
        if status == .running {
            isStartingDaemon = false
            gesto_widget_set_visible(daemonHint, 0)
        }
        gesto_label_set_text(daemonStatusLabel, DaemonStatusModel.statusText(status))
        gesto_widget_set_visible(startButton, DaemonStatusModel.showsStartButton(status) ? 1 : 0)
        gesto_widget_set_sensitive(startButton, isStartingDaemon ? 0 : 1)
    }

    private func showDaemonHint(_ text: String) {
        gesto_label_set_text(daemonHint, text)
        gesto_widget_set_visible(daemonHint, 1)
    }

    /// Starts the daemon as a child of the settings program. The child watch reports the exit only when the
    /// daemon ends, or at once when an earlier daemon already holds the lock (exit 0, no message).
    private func startDaemon() {
        isStartingDaemon = true
        gesto_widget_set_sensitive(startButton, 0)
        gesto_widget_set_visible(daemonHint, 0)
        let started = spawn([daemonExecutable]) { [unowned self] code in
            isStartingDaemon = false
            refreshDaemonStatus()
            if DaemonLockProbe.status(lockFile: daemonLockFile) == .notRunning,
               let text = DaemonStatusModel.exitText(code: code, executablePath: daemonExecutable) {
                showDaemonHint(text)
            }
        }
        if started {
            // The daemon takes its lock a moment after the spawn: one check shortly after, not a repeated timer.
            // Not running yet: the button becomes usable again, a second press is harmless (the second daemon exits 0).
            afterDelay(milliseconds: DaemonStatusModel.startCheckDelayMilliseconds) { [unowned self] in
                isStartingDaemon = false
                refreshDaemonStatus()
            }
        } else {
            isStartingDaemon = false
            refreshDaemonStatus()
            showDaemonHint(DaemonStatusModel.spawnFailedText(executablePath: daemonExecutable))
        }
    }

    /// Puts the settings on the widgets without writing anything back.
    private func apply(_ settings: GestoSettings) {
        isApplying = true
        gesto_switch_set_active(gesturesSwitch, settings.gesturesEnabled ? 1 : 0)
        gesto_switch_set_active(helpBarSwitch, settings.showsHelpBarOnActivation ? 1 : 0)
        gesto_spin_set_value(helpBarDuration, Int32(settings.helpBarDurationSeconds))
        gesto_widget_set_sensitive(helpBarDuration, settings.showsHelpBarOnActivation ? 1 : 0)
        gesto_switch_set_active(autostartSwitch, (autostart?.isEnabled ?? false) ? 1 : 0)
        gesto_widget_set_sensitive(autostartSwitch, autostart == nil ? 0 : 1)
        isApplying = false
    }

    private func setSwitch(_ toggle: Widget, _ isOn: Bool) {
        isApplying = true
        gesto_switch_set_active(toggle, isOn ? 1 : 0)
        isApplying = false
    }

    // MARK: Access

    private func refreshAccess() {
        let state = LinuxAccessState(SystemAccess.facts())
        gesto_label_set_text(accessLabel, state.explanation(executablePath: executablePath))
        // The button only helps while the setup has not run; after it, logging out is the remaining step.
        let offersSetup = state == .setupNeeded || state == .uinputMissing
        gesto_widget_set_visible(setupButton, offersSetup ? 1 : 0)
        gesto_widget_set_visible(terminalHint, offersSetup ? 1 : 0)
        gesto_widget_set_visible(terminalCommand, offersSetup ? 1 : 0)
        if state == .granted { gesto_widget_set_visible(setupHint, 0) }
    }

    private func showSetupHint(_ text: String) {
        gesto_label_set_text(setupHint, text)
        gesto_widget_set_visible(setupHint, 1)
    }

    /// Runs the setup script as root through pkexec, which asks for the password itself.
    private func runSetup() {
        guard let script = LinuxAccessSetup.scriptPath(executablePath: executablePath) else {
            showSetupHint(Localization.text(de: "Der Programmpfad konnte nicht bestimmt werden. Nutze den Befehl unten im Terminal.", en: "The program path could not be determined. Use the command below in a terminal."))
            return
        }
        // pkexec runs the script as root, so only a script that root alone can change qualifies.
        guard let trustedScript = Self.rootOwnedScript(script) else {
            showSetupHint(Localization.text(de: "Das Einrichtungsskript liegt in einem Ordner, den dein Konto ändern kann. Gesto startet es deshalb nicht mit Administratorrechten. Prüfe den Befehl unten und führe ihn im Terminal aus.", en: "The setup script is in a folder that your account can change, so Gesto does not start it with administrator rights. Check the command below and run it in a terminal."))
            return
        }
        gesto_widget_set_sensitive(setupButton, 0)
        gesto_widget_set_visible(setupHint, 0)
        // pkexec runs this as root: the path comes from where this program is installed, not from GESTO_DATA_DIR.
        // Absolute path, so a `pkexec` earlier in PATH is never the one that asks for the password.
        let started = spawn(["/usr/bin/pkexec", trustedScript]) { [unowned self] code in
            gesto_widget_set_sensitive(setupButton, 1)
            switch code {
            case 0:
                refreshAccess()
            case 126, 127:
                // 126: the user cancelled the password dialog; 127: pkexec is not installed.
                showSetupHint(Localization.text(de: "Die Einrichtung wurde abgebrochen oder pkexec fehlt. Der Befehl unten geht im Terminal.", en: "The setup was cancelled or pkexec is missing. The command below works in a terminal."))
            default:
                showSetupHint(Localization.text(de: "Die Einrichtung ist fehlgeschlagen (Code \(code)). Der Befehl unten zeigt die Meldung im Terminal.", en: "The setup failed (code \(code)). The command below shows the message in a terminal."))
            }
        }
        if !started {
            gesto_widget_set_sensitive(setupButton, 1)
            showSetupHint(Localization.text(de: "pkexec konnte nicht gestartet werden. Nutze den Befehl unten im Terminal.", en: "pkexec could not be started. Use the command below in a terminal."))
        }
    }

    /// The canonical path of `script` if `LinuxAccessSetup.isSafeToRunAsRoot` accepts it, else `nil`.
    /// pkexec then gets this resolved path, the one that was checked.
    private static func rootOwnedScript(_ script: String) -> String? {
        guard let resolved = realpath(script, nil) else { return nil }
        defer { free(resolved) }
        let path = String(cString: resolved)
        let safe = LinuxAccessSetup.isSafeToRunAsRoot(path: path) { candidate in
            var info = stat()
            guard lstat(candidate, &info) == 0 else { return nil }
            return LinuxAccessSetup.PathStatus(
                ownerID: info.st_uid,
                mode: UInt32(info.st_mode),
                isSymbolicLink: (info.st_mode & S_IFMT) == S_IFLNK
            )
        }
        return safe ? path : nil
    }
}
#endif
