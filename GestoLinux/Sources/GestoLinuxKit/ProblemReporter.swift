import GestoCore
/// Problems the user must see (issue #168). Titles and bodies are German UI text.
public enum LinuxProblem: Hashable, Sendable {
    /// Gesto cannot read mice or write `/dev/uinput`; the state says why.
    case inputAccessMissing(LinuxAccessState)
    /// The virtual keyboard could not be created.
    case keyboardUnavailable
    /// A shortcut could not be written to the virtual keyboard.
    case keyboardWriteFailed
    /// The evdev reader ended without being asked to.
    case readerStopped
    /// The chosen trigger cannot run here (Wayland, no XInput 2, a key already taken); the right-button drag runs.
    case triggerUnavailable

    public var title: String {
        switch self {
        case .inputAccessMissing: Localization.text(de: "Gesto hat keinen Zugriff auf die Maus", en: "Gesto has no access to the mouse")
        case .keyboardUnavailable: Localization.text(de: "Gesto kann keine Tastenkürzel senden", en: "Gesto cannot send keyboard shortcuts")
        case .keyboardWriteFailed: Localization.text(de: "Ein Tastenkürzel ging verloren", en: "A keyboard shortcut was lost")
        case .readerStopped: Localization.text(de: "Gesten sind ausgefallen", en: "Gestures stopped working")
        case .triggerUnavailable: Localization.text(de: "Der Auslöser funktioniert nicht", en: "The trigger does not work")
        }
    }

    public func body(executablePath: String) -> String {
        switch self {
        case .inputAccessMissing(let state):
            state.explanation(executablePath: executablePath)
        case .keyboardUnavailable:
            Localization.text(
                de: "Die virtuelle Tastatur fehlt. Prüfe den Zugriff in den Gesto-Einstellungen.",
                en: "The virtual keyboard is missing. Check the access in the Gesto settings."
            )
        case .keyboardWriteFailed:
            Localization.text(
                de: "Gesto konnte das Kürzel nicht senden. Prüfe den Zugriff in den Gesto-Einstellungen.",
                en: "Gesto could not send the shortcut. Check the access in the Gesto settings."
            )
        case .readerStopped:
            Localization.text(
                de: "Gesto liest die Maus nicht mehr. Starte Gesto neu.",
                en: "Gesto no longer reads the mouse. Restart Gesto."
            )
        case .triggerUnavailable:
            Localization.text(
                de: "Die gewählte Taste ist von einem anderen Programm belegt oder diese Sitzung unterstützt den gewählten Auslöser nicht. Bis dahin gilt Rechtsklick ziehen.",
                en: "The chosen key is taken by another program, or this session does not support the chosen trigger. Until then, right-click and drag applies."
            )
        }
    }
}

/// Delivers each problem once until `resolve` is called for it, so a repeating failure (every gesture
/// while the keyboard is gone) does not flood the user with notifications.
@MainActor
public final class ProblemReporter {
    public private(set) var active: Set<LinuxProblem> = []
    private let deliver: @MainActor (LinuxProblem) -> Void

    public init(deliver: @escaping @MainActor (LinuxProblem) -> Void) {
        self.deliver = deliver
    }

    public func report(_ problem: LinuxProblem) {
        if active.insert(problem).inserted {
            deliver(problem)
        }
    }

    public func resolve(_ problem: LinuxProblem) {
        active.remove(problem)
    }

    /// Reports or resolves `.triggerUnavailable` after the daemon chose the trigger to run. A silent fallback
    /// (`pending`) leaves an open report as it is, so it is not delivered a second time.
    public func triggerApplied(_ effective: EffectiveTrigger, wanted: GestureTrigger) {
        if effective.reportsProblem {
            report(.triggerUnavailable)
        } else if effective.trigger == wanted {
            resolve(.triggerUnavailable)
        }
    }

    /// Resolves every `.inputAccessMissing` case.
    public func resolveInputAccess() {
        active = active.filter {
            if case .inputAccessMissing = $0 { false } else { true }
        }
    }
}
