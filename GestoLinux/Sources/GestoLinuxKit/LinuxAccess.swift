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
            return Localization.text(de: "Zugriff eingerichtet.", en: "Access set up.")
        case .setupNeeded:
            return Localization.text(
                de: """
                    Gesto braucht einmalig Zugriff auf Mäuse und /dev/uinput. Klicke auf „Einrichten…“ oder führe im \
                    Terminal \(command) aus. Tastaturen bleiben unzugänglich; über /dev/uinput \
                    sendet Gesto Tastenkürzel. Hinweis: Dieser Zugriff gilt für die ganze Sitzung, jedes Programm \
                    unter deinem Benutzerkonto kann darüber Tasten senden, nicht nur Gesto.
                    """,
                en: """
                    Gesto needs one-time access to mice and /dev/uinput. Click “Set Up…” or run \
                    \(command) in a terminal. Keyboards stay inaccessible; Gesto sends keyboard \
                    shortcuts through /dev/uinput. Note: this access applies to the whole session, and any program \
                    under your user account can send keys through it, not only Gesto.
                    """
            )
        case .uinputMissing:
            return Localization.text(de: "Das Kernelmodul uinput fehlt. Die Einrichtung lädt es: \(command)", en: "The kernel module uinput is missing. The setup loads it: \(command)")
        case .reloginNeeded:
            return Localization.text(de: "Die Regel ist installiert. Melde dich einmal ab und wieder an.", en: "The rule is installed. Log out and back in once.")
        }
    }
}

/// The one-time setup that grants access (issue #171): a udev rule for mice and /dev/uinput only.
public enum LinuxAccessSetup {
    public static let ruleFileName = "70-gesto.rules"
    public static let rulePath = "/etc/udev/rules.d/70-gesto.rules"
    public static let scriptName = "setup-permissions.sh"

    /// Shell command to run the setup script matching `executablePath`.
    /// Falls back to `sudo /usr/share/gesto/setup-permissions.sh` if `executablePath` is relative or contains
    /// control/format characters.
    public static func terminalCommand(executablePath: String) -> String {
        guard let raw = scriptPath(executablePath: executablePath) else {
            return "sudo /usr/share/gesto/\(scriptName)"
        }
        let path = normalized(raw)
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
    /// Returns `nil` if `executablePath` is not absolute or contains control/format characters, so `pkexec`
    /// never receives a relative or tainted path. `GESTO_DATA_DIR` is ignored (`environment: [:]`).
    public static func scriptPath(executablePath: String) -> String? {
        guard LinuxPaths.isSafeAbsoluteExecutablePath(executablePath) else { return nil }
        return LinuxPaths.dataDirectory(environment: [:], executablePath: executablePath) + "/" + scriptName
    }

    /// Owner, permission bits and link flag of one path, as `lstat` reports them.
    public struct PathStatus: Equatable, Sendable {
        public let ownerID: UInt32
        public let mode: UInt32
        public let isSymbolicLink: Bool

        public init(ownerID: UInt32, mode: UInt32, isSymbolicLink: Bool) {
            self.ownerID = ownerID
            self.mode = mode
            self.isSymbolicLink = isSymbolicLink
        }
    }

    /// `true` if pkexec may run the script at `path` as root: `path` is absolute and canonical (no empty,
    /// `.` or `..` components), and the file and every directory above it exist, are no symbolic links,
    /// belong to root and are not writable by group or others. The .deb's `/usr/share/gesto` passes; a local
    /// install under `~/.local` does not, so no program of the user can swap the script before the
    /// password prompt. `status` returns `nil` for a path that cannot be read.
    public static func isSafeToRunAsRoot(path: String, status: (String) -> PathStatus?) -> Bool {
        guard path.hasPrefix("/") else { return false }
        let components = path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        guard !components.isEmpty,
              !components.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." })
        else { return false }
        var paths = ["/"]
        var current = ""
        for component in components {
            current += "/" + component
            paths.append(current)
        }
        return paths.allSatisfy { candidate in
            guard let info = status(candidate) else { return false }
            return info.ownerID == 0 && !info.isSymbolicLink && info.mode & 0o022 == 0
        }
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
