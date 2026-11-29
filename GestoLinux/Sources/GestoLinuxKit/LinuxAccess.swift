import GestoCore

/// What the system allows Gesto right now (issue #171). Collected by the platform layer with access(2).
public struct LinuxAccessFacts: Equatable, Sendable {
    public var uinputExists: Bool
    public var uinputWritable: Bool
    public var ruleInstalled: Bool
    public var anyEventNodeReadable: Bool

    public init(uinputExists: Bool, uinputWritable: Bool, ruleInstalled: Bool, anyEventNodeReadable: Bool) {
        self.uinputExists = uinputExists
        self.uinputWritable = uinputWritable
        self.ruleInstalled = ruleInstalled
        self.anyEventNodeReadable = anyEventNodeReadable
    }
}

/// Access state derived from `LinuxAccessFacts`, with the explanation the user sees.
public enum LinuxAccessState: Equatable, Sendable, Hashable {
    case granted
    case setupNeeded
    case uinputMissing
    case reloginNeeded

    /// In this order: both rights → granted; no /dev/uinput → module missing; rule present → the ACLs
    /// are not applied yet; otherwise the setup is needed.
    public init(_ facts: LinuxAccessFacts) {
        if facts.uinputWritable && facts.anyEventNodeReadable {
            self = .granted
        } else if !facts.uinputExists {
            self = .uinputMissing
        } else if facts.ruleInstalled {
            self = .reloginNeeded
        } else {
            self = .setupNeeded
        }
    }

    /// German explanation for the settings window and notifications; names the setup command.
    public func explanation(executablePath: String) -> String {
        let command = LinuxAccessSetup.terminalCommand(executablePath: executablePath)
        switch self {
        case .granted:
            return "Zugriff eingerichtet."
        case .setupNeeded:
            return """
                Gesto braucht einmalig Zugriff auf Mäuse und /dev/uinput. Klicke auf „Einrichten…“ oder führe im \
                Terminal \(command) aus. Tastaturen bleiben unzugänglich; über /dev/uinput \
                sendet Gesto Tastenkürzel. Hinweis: Dieser Zugriff gilt für die ganze Sitzung, jedes Programm \
                unter deinem Benutzerkonto kann darüber Tasten senden, nicht nur Gesto.
                """
        case .uinputMissing:
            return "Das Kernelmodul uinput fehlt. Die Einrichtung lädt es: \(command)"
        case .reloginNeeded:
            return "Die Regel ist installiert. Melde dich einmal ab und wieder an."
        }
    }
}

/// The one-time setup that grants access (issue #171): a udev rule for mice and /dev/uinput only.
public enum LinuxAccessSetup {
    public static let ruleFileName = "70-gesto.rules"
    public static let rulePath = "/etc/udev/rules.d/70-gesto.rules"
    public static let scriptName = "setup-permissions.sh"

    /// Shell command to run the setup script matching `executablePath`.
    /// Falls back to `sudo setup-permissions.sh` if `executablePath` contains control characters.
    public static func terminalCommand(executablePath: String) -> String {
        if executablePath.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7f }) {
            return "sudo \(scriptName)"
        }
        let path = normalized(scriptPath(executablePath: executablePath))
        return "sudo \(shellQuoted(path))"
    }

    private static func normalized(_ path: String) -> String {
        guard path.hasPrefix("/") else { return path }
        var parts: [Substring] = []
        for component in path.split(separator: "/") {
            if component == "." { continue }
            if component == ".." {
                if !parts.isEmpty { parts.removeLast() }
            } else {
                parts.append(component)
            }
        }
        return "/" + parts.joined(separator: "/")
    }

    private static func shellQuoted(_ path: String) -> String {
        let safe = path.unicodeScalars.allSatisfy { scalar in
            (scalar >= "a" && scalar <= "z")
                || (scalar >= "A" && scalar <= "Z")
                || (scalar >= "0" && scalar <= "9")
                || scalar == "/" || scalar == "." || scalar == "_" || scalar == "-"
        }
        if safe { return path }
        return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// The setup script that belongs to the program at `executablePath`: `<directory>/../share/gesto/<script>`.
    /// This is the file `pkexec` runs as root, so it comes from the program's own location and never from an
    /// environment variable (`GESTO_DATA_DIR` only moves the profile folder).
    public static func scriptPath(executablePath: String) -> String {
        LinuxPaths.dataDirectory(environment: [:], executablePath: executablePath) + "/" + scriptName
    }

    /// Exact rule text; must equal `setup-permissions.sh --print-rule` (a test compares both).
    /// `uaccess` gives the logged-in user an ACL; keyboards, touchpads and devices with keys are left out,
    /// so Gesto can never read what is typed.
    public static let expectedRule = """
        # Gesto (issue #171): the logged-in user may read mice and write /dev/uinput. Keyboards stay closed.
        SUBSYSTEM=="input", KERNEL=="event[0-9]*", ENV{ID_INPUT_MOUSE}=="1", ENV{ID_INPUT_KEY}!="1", ENV{ID_INPUT_KEYBOARD}!="1", ENV{ID_INPUT_TOUCHPAD}!="1", TAG+="uaccess"
        KERNEL=="uinput", SUBSYSTEM=="misc", OPTIONS+="static_node=uinput", TAG+="uaccess"

        """
}
