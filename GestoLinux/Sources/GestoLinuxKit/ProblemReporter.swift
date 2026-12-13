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
        case .inputAccessMissing: "Gesto hat keinen Zugriff auf die Maus"
        case .keyboardUnavailable: "Gesto kann keine Tastenkürzel senden"
        case .keyboardWriteFailed: "Ein Tastenkürzel ging verloren"
        case .readerStopped: "Gesten sind ausgefallen"
        case .triggerUnavailable: "Der Auslöser funktioniert nicht"
        }
    }

    public func body(executablePath: String) -> String {
        switch self {
        case .inputAccessMissing(let state):
            state.explanation(executablePath: executablePath)
        case .keyboardUnavailable:
            "Die virtuelle Tastatur fehlt. Prüfe den Zugriff in den Gesto-Einstellungen."
        case .keyboardWriteFailed:
            "Gesto konnte das Kürzel nicht senden. Prüfe den Zugriff in den Gesto-Einstellungen."
        case .readerStopped:
            "Gesto liest die Maus nicht mehr. Starte Gesto neu."
        case .triggerUnavailable:
            "Die gewählte Taste ist von einem anderen Programm belegt, XInput2 fehlt oder die Sitzung ist kein X11. Bis dahin gilt Rechtsklick ziehen."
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

    /// Resolves every `.inputAccessMissing` case.
    public func resolveInputAccess() {
        active = active.filter {
            if case .inputAccessMissing = $0 { false } else { true }
        }
    }
}
