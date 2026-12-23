/// What is known about the extension and the running GNOME Shell.
public struct GnomeExtensionFacts: Equatable, Sendable {
    /// What `GetExtensionInfo` of `org.gnome.Shell.Extensions` answered.
    public enum Answer: Equatable, Sendable {
        /// An empty answer: the running shell does not know the extension.
        case unknownExtension
        /// The shell's state number and the version it has loaded.
        case extensionInfo(state: Int, version: String?)
    }

    public var isGnomeSession: Bool
    /// Such as "46.0"; `nil` if it could not be asked.
    public var shellVersion: String?
    /// Whether a copy is in the home folder, and its version (`nil` for a source install).
    public var isInstalled: Bool
    public var installedVersion: String?
    /// Whether the user's list of enabled extensions holds it.
    public var isEnabled: Bool
    /// `nil` without an answer.
    public var answer: Answer?

    public init(
        isGnomeSession: Bool, shellVersion: String?, isInstalled: Bool, installedVersion: String?, isEnabled: Bool,
        answer: Answer?
    ) {
        self.isGnomeSession = isGnomeSession
        self.shellVersion = shellVersion
        self.isInstalled = isInstalled
        self.installedVersion = installedVersion
        self.isEnabled = isEnabled
        self.answer = answer
    }
}

/// The state of Gesto's GNOME Shell extension as the settings show it. Pure: the caller asks the shell.
public enum GnomeExtensionState: Equatable, Sendable {
    case notGnome
    case unsupported(version: String)
    case off
    /// The shell loads a new or changed extension only at the next login.
    case needsRelogin
    case active
    case failed

    /// The shell versions the extension is written for, as text for the settings; the daemon's handshake decides.
    public static var supportedShellVersion: String {
        ShellHandshake.supportedShellMajors.sorted().map(String.init).joined(separator: ", ")
    }

    public static func resolve(_ facts: GnomeExtensionFacts) -> GnomeExtensionState {
        guard facts.isGnomeSession else { return .notGnome }
        if let version = facts.shellVersion,
           !(version.split(separator: ".").first.flatMap { Int($0) }.map(ShellHandshake.supportedShellMajors.contains) ?? false) {
            return .unsupported(version: version)
        }
        guard facts.isInstalled, facts.isEnabled else { return .off }
        guard case .extensionInfo(let state, let version) = facts.answer, version == facts.installedVersion else {
            return .needsRelogin
        }
        // ExtensionState of GNOME Shell: 1 active, 3 error, 4 out of date.
        switch state {
        case 1: return .active
        case 3, 4: return .failed
        default: return .needsRelogin
        }
    }
}
