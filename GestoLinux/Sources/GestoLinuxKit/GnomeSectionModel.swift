import GestoCore

/// What Gesto's GNOME Shell extension can do so far. The settings unlock and hint by this alone, so the steps that
/// add drawing and triggers to the extension change only `current`.
public struct GnomeExtensionAbilities: Equatable, Sendable {
    /// HUD, trail line, help bar and menus.
    public var drawsOverlay: Bool
    /// Triggers with modifier keys and keys, not only mouse buttons.
    public var offersExtendedTriggers: Bool

    public init(drawsOverlay: Bool, offersExtendedTriggers: Bool) {
        self.drawsOverlay = drawsOverlay
        self.offersExtendedTriggers = offersExtendedTriggers
    }

    public static let current = GnomeExtensionAbilities(drawsOverlay: true, offersExtendedTriggers: true)
}

/// The "GNOME-Erweiterung" section of the general pane, without GTK: texts, the switch and what a session allows.
public enum GnomeSectionModel {
    // MARK: The enabled and disabled lists of `org.gnome.shell`

    /// Both lists after switching on: the disabled list wins in GNOME, so the extension leaves it. Every other entry
    /// and the order stay.
    public static func enabling(enabled: [String], disabled: [String]) -> (enabled: [String], disabled: [String]) {
        let uuid = LinuxPaths.gnomeExtensionUUID
        return (enabled.contains(uuid) ? enabled : enabled + [uuid], disabled.filter { $0 != uuid })
    }

    public static func disabling(enabled: [String]) -> [String] {
        enabled.filter { $0 != LinuxPaths.gnomeExtensionUUID }
    }

    public static func isEnabled(enabled: [String], disabled: [String]) -> Bool {
        let uuid = LinuxPaths.gnomeExtensionUUID
        return enabled.contains(uuid) && !disabled.contains(uuid)
    }

    // MARK: Switching

    /// The copy of the extension and the two settings.
    public struct Desktop {
        let isInstalled: () -> Bool
        let install: () throws -> Void
        let remove: () throws -> Void
        let enabled: () -> [String]
        let disabled: () -> [String]
        /// `false` if the setting could not be written.
        let setEnabled: ([String]) -> Bool
        let setDisabled: ([String]) -> Bool

        public init(
            isInstalled: @escaping () -> Bool,
            install: @escaping () throws -> Void, remove: @escaping () throws -> Void,
            enabled: @escaping () -> [String], disabled: @escaping () -> [String],
            setEnabled: @escaping ([String]) -> Bool, setDisabled: @escaping ([String]) -> Bool
        ) {
            self.isInstalled = isInstalled
            self.install = install
            self.remove = remove
            self.enabled = enabled
            self.disabled = disabled
            self.setEnabled = setEnabled
            self.setDisabled = setDisabled
        }
    }

    public enum Failure: Equatable, Sendable {
        case copyFailed, settingFailed, removeFailed
    }

    /// Copies first: without a copy no setting changes. If a setting then cannot be written, a copy that was made here
    /// goes again.
    public static func turnOn(_ desktop: Desktop) -> Failure? {
        let hadCopy = desktop.isInstalled()
        do {
            try desktop.install()
        } catch {
            return .copyFailed
        }
        let enabled = desktop.enabled()
        let disabled = desktop.disabled()
        let next = enabling(enabled: enabled, disabled: disabled)
        let written = (next.disabled == disabled || desktop.setDisabled(next.disabled))
            && (next.enabled == enabled || desktop.setEnabled(next.enabled))
        guard written else {
            if !hadCopy { try? desktop.remove() }
            return .settingFailed
        }
        return nil
    }

    /// The setting first: a copy that GNOME still wants to load stays.
    public static func turnOff(_ desktop: Desktop) -> Failure? {
        let enabled = desktop.enabled()
        let next = disabling(enabled: enabled)
        if next != enabled, !desktop.setEnabled(next) { return .settingFailed }
        do {
            try desktop.remove()
        } catch {
            return .removeFailed
        }
        return nil
    }

    // MARK: Content

    public static var sectionTitle: String { Localization.text(de: "GNOME-Erweiterung", en: "GNOME Extension") }
    public static var switchTitle: String {
        Localization.text(de: "GNOME-Erweiterung verwenden", en: "Use the GNOME extension")
    }
    public static var explanation: String {
        Localization.text(
            de: "Die Erweiterung sagt Gesto, welches Fenster aktiv ist, damit App-Profile wirken, und zeigt HUD, Linie, Hilfeleiste und Menüs. Sie spricht nur mit Gesto auf diesem Rechner. Markierten Text liest sie nur für das Such-Menü.",
            en: "The extension tells Gesto which window is active, so app profiles work, and shows the HUD, line, help bar and menus. It only talks to Gesto on this computer. It reads selected text only for the search menu."
        )
    }

    /// What the section shows.
    public struct Content: Equatable, Sendable {
        /// `nil` while the shell has not answered.
        public var state: GnomeExtensionState?
        public var status: String
        /// A second line: a failed switch or extensions that are off in GNOME.
        public var notice: String?
        public var isSwitchOn: Bool
        public var isSwitchSensitive: Bool
    }

    /// `facts` is `nil` until the shell answered or gave up. `settingsAvailable`: the schema of GNOME Shell exists.
    public static func content(
        facts: GnomeExtensionFacts?, settingsAvailable: Bool, userExtensionsDisabled: Bool, failure: Failure?
    ) -> Content {
        guard settingsAvailable else {
            return Content(
                state: nil,
                status: Localization.text(
                    de: "Die GNOME-Einstellungen für Erweiterungen fehlen auf diesem System.",
                    en: "The GNOME settings for extensions are missing on this system."
                ),
                notice: nil, isSwitchOn: false, isSwitchSensitive: false
            )
        }
        guard let facts else {
            return Content(
                state: nil, status: Localization.text(de: "Status wird geprüft …", en: "Checking status…"),
                notice: nil, isSwitchOn: false, isSwitchSensitive: false
            )
        }
        var state = GnomeExtensionState.resolve(facts)
        let isOn = facts.isInstalled && facts.isEnabled
        // An unsupported shell locks the switch only while it is off: an installed copy stays switchable, so the user
        // can turn it off again.
        var isUnsupported = false
        if case .unsupported = state { isUnsupported = true }
        let isSensitive = !isUnsupported || isOn
        var status = statusText(state)
        var notice = failure.map(failureText)
        if userExtensionsDisabled, !isUnsupported {
            let text = Localization.text(
                de: "In GNOME sind Erweiterungen insgesamt ausgeschaltet. Schalte sie in der App „Erweiterungen“ ein.",
                en: "Extensions are turned off in GNOME. Turn them on in the “Extensions” app."
            )
            if isOn {
                // Nothing else helps, whatever the shell says about this one.
                status = text
                state = .needsRelogin
            } else {
                notice = notice ?? text
            }
        }
        return Content(state: state, status: status, notice: notice, isSwitchOn: isOn, isSwitchSensitive: isSensitive)
    }

    static func statusText(_ state: GnomeExtensionState) -> String {
        switch state {
        case .notGnome:
            ""
        case .unsupported(let version):
            Localization.text(
                de: "Gesto unterstützt GNOME Shell \(GnomeExtensionState.supportedShellVersion). Hier läuft GNOME Shell \(version).",
                en: "Gesto supports GNOME Shell \(GnomeExtensionState.supportedShellVersion). This is GNOME Shell \(version)."
            )
        case .off:
            Localization.text(
                de: "Ausgeschaltet. Gesten wirken in allen Apps gleich.",
                en: "Off. Gestures work the same in all apps."
            )
        case .needsRelogin:
            Localization.text(
                de: "Melde dich einmal ab und wieder an, damit GNOME die Erweiterung lädt.",
                en: "Log out and back in once so GNOME loads the extension."
            )
        case .active:
            Localization.text(
                de: "Aktiv. App-Profile wirken, solange Gesto läuft.",
                en: "Active. App profiles work while Gesto is running."
            )
        case .failed:
            Localization.text(
                de: "GNOME konnte die Erweiterung nicht laden. Schalte sie aus und wieder ein und melde dich dann neu an.",
                en: "GNOME could not load the extension. Turn it off and on again, then log in again."
            )
        }
    }

    private static func failureText(_ failure: Failure) -> String {
        switch failure {
        case .copyFailed:
            Localization.text(
                de: "Die Erweiterung konnte nicht kopiert werden. Es wurde nichts geändert.",
                en: "The extension could not be copied. Nothing was changed."
            )
        case .settingFailed:
            Localization.text(
                de: "Die GNOME-Einstellung konnte nicht geändert werden.",
                en: "The GNOME setting could not be changed."
            )
        case .removeFailed:
            Localization.text(
                de: "Die Erweiterung ist ausgeschaltet, ihre Dateien konnten aber nicht gelöscht werden.",
                en: "The extension is off, but its files could not be deleted."
            )
        }
    }

    // MARK: What a session allows

    /// Whether the HUD, line and help bar settings of the appearance pane are usable.
    public static func drawingSettingsAreEditable(
        session: LinuxSession, state: GnomeExtensionState?, abilities: GnomeExtensionAbilities = .current
    ) -> Bool {
        switch session {
        case .x11, .unknown: true
        case .wayland: false
        case .gnomeWayland: abilities.drawsOverlay && state == .active
        }
    }

    /// The hint above the appearance pane, `nil` without one.
    public static func appearanceHint(
        session: LinuxSession, state: GnomeExtensionState?, abilities: GnomeExtensionAbilities = .current
    ) -> String? {
        if drawingSettingsAreEditable(session: session, state: state, abilities: abilities) { return nil }
        guard session == .gnomeWayland else { return AppearancePaneModel.waylandHint }
        guard abilities.drawsOverlay else {
            return Localization.text(
                de: "Mit GNOME unter Wayland erscheinen noch kein HUD, keine Linie und keine Hilfeleiste. Diese Einstellungen wirken nur unter X11.",
                en: "With GNOME under Wayland there is no HUD, no line and no help bar yet. These settings only take effect under X11."
            )
        }
        return Localization.text(
            de: "HUD, Linie und Hilfeleiste gibt es erst, wenn die GNOME-Erweiterung aktiv ist (Tab „Allgemein“).",
            en: "HUD, line and help bar need the GNOME extension to be active (General tab)."
        )
    }

    /// The text below the trigger under Wayland, `nil` without one.
    public static func triggerNote(
        session: LinuxSession, state: GnomeExtensionState?, trigger: GestureTrigger,
        abilities: GnomeExtensionAbilities = .current
    ) -> String? {
        guard LinuxTriggerMapping.isOffered(trigger, session: session) else {
            return LinuxTriggerPresentation.waylandSuperNote
        }
        guard showsWaylandTriggerHint(session: session, state: state, abilities: abilities) else {
            return session == .gnomeWayland ? LinuxTriggerPresentation.waylandNote(trigger) : nil
        }
        return session == .gnomeWayland && abilities.offersExtendedTriggers
            ? LinuxTriggerPresentation.waylandExtensionHint
            : LinuxTriggerPresentation.waylandHint
    }

    /// Whether the trigger section says that only mouse buttons work.
    public static func showsWaylandTriggerHint(
        session: LinuxSession, state: GnomeExtensionState?, abilities: GnomeExtensionAbilities = .current
    ) -> Bool {
        switch session {
        case .x11, .unknown: false
        case .wayland: true
        case .gnomeWayland: !(abilities.offersExtendedTriggers && state == .active)
        }
    }
}
