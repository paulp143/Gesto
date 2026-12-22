#if os(Linux)
import CGestoGtk
import Foundation
import GestoCore
import GestoLinuxKit
import GestoLinuxSystem

/// Holds the Swift closure behind the answer of the shell; released when the query is over.
private final class ShellAnswerBox {
    let action: (String?, GnomeExtensionFacts.Answer?) -> Void
    init(_ action: @escaping (String?, GnomeExtensionFacts.Answer?) -> Void) { self.action = action }
}

private let releaseShellAnswerBox: gesto_release = { context in
    if let context { Unmanaged<ShellAnswerBox>.fromOpaque(context).release() }
}

/// The "GNOME-Erweiterung" section of the general pane, only in a GNOME Wayland session: one switch and the state of
/// the extension. The shell is asked when the window opens and after switching, never on a timer.
final class GnomeSection {
    private static let timeoutMilliseconds: UInt32 = 3000

    let root: Widget
    /// The state for the other panes, `nil` while the shell has not answered.
    var onStateChange: ((GnomeExtensionState?) -> Void)?

    private let installer: GnomeExtensionInstaller
    private let toggle: Widget
    private let statusLabel: Widget
    private let noticeLabel: Widget
    private let settingsAvailable = gesto_shell_settings_available() == 1
    /// `nil` until the shell answered or gave up.
    private var shell: (version: String?, answer: GnomeExtensionFacts.Answer?)?
    private var failure: GnomeSectionModel.Failure?
    /// Set while the switch is set from code, so its signal does not switch anything.
    private var isApplying = false

    init(environment: [String: String], executablePath: String) {
        installer = GnomeExtensionInstaller(environment: environment, executablePath: executablePath)
        root = gesto_box_new(1, 6)
        gesto_box_append(root, heading(GnomeSectionModel.sectionTitle))
        toggle = gesto_switch_new()
        gesto_box_append(root, settingsRow(GnomeSectionModel.switchTitle, control: toggle))
        statusLabel = gesto_label_new("")!
        gesto_label_set_wrap(statusLabel, 1)
        gesto_box_append(root, statusLabel)
        noticeLabel = gesto_label_new("")!
        gesto_label_set_wrap(noticeLabel, 1)
        gesto_box_append(root, noticeLabel)
        gesto_box_append(root, hint(GnomeSectionModel.explanation))
        onSwitchChanged(toggle) { [unowned self] isOn in self.switched(isOn) }
    }

    /// Shows what is known and asks the shell again.
    func refresh() {
        show()
        guard settingsAvailable else { return }
        let context = Unmanaged.passRetained(ShellAnswerBox { [unowned self] version, answer in
            self.shell = (version, answer)
            self.show()
        }).toOpaque()
        gesto_shell_query(LinuxPaths.gnomeExtensionUUID, Self.timeoutMilliseconds, { context, version, answered, known, state, loaded in
            guard let context else { return }
            var answer: GnomeExtensionFacts.Answer?
            if answered == 1 {
                answer = known == 1
                    ? .extensionInfo(state: Int(state), version: loaded.map { String(cString: $0) })
                    : .unknownExtension
            }
            Unmanaged<ShellAnswerBox>.fromOpaque(context).takeUnretainedValue()
                .action(version.map { String(cString: $0) }, answer)
        }, context, releaseShellAnswerBox)
    }

    /// Ends a running question; for the closing window.
    func cancel() {
        gesto_shell_query_cancel()
    }

    private func switched(_ isOn: Bool) {
        guard !isApplying else { return }
        failure = isOn ? GnomeSectionModel.turnOn(desktop) : GnomeSectionModel.turnOff(desktop)
        refresh()
    }

    private var desktop: GnomeSectionModel.Desktop {
        let installer = installer
        return GnomeSectionModel.Desktop(
            isInstalled: { installer.isInstalled },
            install: { try installer.install() },
            remove: { try installer.remove() },
            enabled: { Self.list("enabled-extensions") },
            disabled: { Self.list("disabled-extensions") },
            setEnabled: { Self.setList("enabled-extensions", $0) },
            setDisabled: { Self.setList("disabled-extensions", $0) }
        )
    }

    private static func list(_ key: String) -> [String] {
        guard let list = gesto_shell_get_list(key) else { return [] }
        defer { gesto_shell_free_list(list) }
        var values: [String] = []
        while let value = list[values.count] { values.append(String(cString: value)) }
        return values
    }

    /// GSettings copies the strings, so the copies are freed here.
    private static func setList(_ key: String, _ values: [String]) -> Bool {
        let copies: [UnsafeMutablePointer<CChar>?] = values.map { strdup($0) }
        defer { copies.forEach { free($0) } }
        let pointers: [UnsafePointer<CChar>?] = copies.map { $0.map { UnsafePointer($0) } } + [nil]
        return gesto_shell_set_list(key, pointers) == 1
    }

    private var facts: GnomeExtensionFacts? {
        guard let shell else { return nil }
        return GnomeExtensionFacts(
            isGnomeSession: true,
            shellVersion: shell.version,
            isInstalled: installer.isInstalled,
            installedVersion: installer.installedVersion(),
            isEnabled: GnomeSectionModel.isEnabled(
                enabled: Self.list("enabled-extensions"), disabled: Self.list("disabled-extensions")
            ),
            answer: shell.answer
        )
    }

    private func show() {
        let content = GnomeSectionModel.content(
            facts: facts,
            settingsAvailable: settingsAvailable,
            userExtensionsDisabled: gesto_shell_user_extensions_disabled() == 1,
            failure: failure
        )
        isApplying = true
        gesto_switch_set_active(toggle, content.isSwitchOn ? 1 : 0)
        isApplying = false
        gesto_widget_set_sensitive(toggle, content.isSwitchSensitive ? 1 : 0)
        gesto_label_set_text(statusLabel, content.status)
        gesto_label_set_text(noticeLabel, content.notice ?? "")
        gesto_widget_set_visible(noticeLabel, content.notice == nil ? 0 : 1)
        onStateChange?(content.state)
    }
}
#endif
