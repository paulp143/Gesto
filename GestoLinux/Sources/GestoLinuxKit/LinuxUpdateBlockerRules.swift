import GestoCore

/// What the update helper found out about the install it runs from (issue #206). Collected by the system
/// layer (`LinuxInstallInspector`), judged here so the rules are testable without a file system.
public struct LinuxInstallFacts: Equatable, Sendable {
    /// The install prefix: the folder that holds `bin` and `share` (for example `~/.local/opt/gesto`).
    public let prefix: String
    /// The absolute home directory of the user, if known.
    public let home: String?
    /// `true` if the prefix is a real directory (no symbolic link) owned by this user.
    public let prefixIsOwnedRealDirectory: Bool
    /// `true` if `share/gesto/update-key.gpg` exists in the install.
    public let hasUpdateKey: Bool
    /// `true` if `share/gesto/version` holds a valid release version.
    public let hasValidVersionFile: Bool
    public let isOnReadOnlyFileSystem: Bool
    /// `true` if the parent folder of the prefix lets this user swap the prefix.
    public let canReplacePrefix: Bool

    public init(
        prefix: String,
        home: String?,
        prefixIsOwnedRealDirectory: Bool,
        hasUpdateKey: Bool,
        hasValidVersionFile: Bool,
        isOnReadOnlyFileSystem: Bool,
        canReplacePrefix: Bool
    ) {
        self.prefix = prefix
        self.home = home
        self.prefixIsOwnedRealDirectory = prefixIsOwnedRealDirectory
        self.hasUpdateKey = hasUpdateKey
        self.hasValidVersionFile = hasValidVersionFile
        self.isOnReadOnlyFileSystem = isOnReadOnlyFileSystem
        self.canReplacePrefix = canReplacePrefix
    }
}

/// Decides whether a Linux install can replace itself without root (issue #206).
public enum LinuxUpdateBlockerRules {
    /// The first reason that applies, in the order `systemManaged`, `notReleaseSigned`, `readOnlyVolume`,
    /// `folderNotWritable`; `nil` means the install can replace itself.
    public static func blocker(_ facts: LinuxInstallFacts) -> UpdateInstallBlocker? {
        if !isInsideHome(facts.prefix, home: facts.home) { return .systemManaged }
        if !facts.hasUpdateKey || !facts.hasValidVersionFile { return .notReleaseSigned }
        if facts.isOnReadOnlyFileSystem { return .readOnlyVolume }
        if !facts.prefixIsOwnedRealDirectory || !facts.canReplacePrefix { return .folderNotWritable }
        return nil
    }

    /// `true` if `prefix` lies below the home directory. The home directory itself and `/` do not count.
    public static func isInsideHome(_ prefix: String, home: String?) -> Bool {
        guard let home, home != "/" else { return false }
        return prefix.hasPrefix(home + "/")
    }

    /// `true` for the prefix of the .deb package.
    public static func isDebianPackage(prefix: String) -> Bool {
        prefix == "/usr"
    }
}
