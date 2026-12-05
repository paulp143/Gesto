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
    /// `true` if `share/gesto/update-key.gpg` and its fingerprint `share/gesto/update-key.fingerprint` exist.
    public let hasUpdateKey: Bool
    /// `true` if `share/gesto/version` holds a valid release version.
    public let hasValidVersionFile: Bool
    public let isOnReadOnlyFileSystem: Bool
    /// `true` if the parent folder of the prefix lets this user swap the prefix.
    public let canReplacePrefix: Bool
    /// `true` if the prefix is named `gesto` and holds only `bin` and `share` at the top (see `isDedicatedFolder`).
    public let hasOnlyGestoEntries: Bool

    public init(
        prefix: String,
        home: String?,
        prefixIsOwnedRealDirectory: Bool,
        hasUpdateKey: Bool,
        hasValidVersionFile: Bool,
        isOnReadOnlyFileSystem: Bool,
        canReplacePrefix: Bool,
        hasOnlyGestoEntries: Bool
    ) {
        self.hasOnlyGestoEntries = hasOnlyGestoEntries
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
    /// `folderNotWritable`, `notDedicatedFolder`; `nil` means the install can replace itself.
    public static func blocker(_ facts: LinuxInstallFacts) -> UpdateInstallBlocker? {
        if !isInsideHome(facts.prefix, home: facts.home) { return .systemManaged }
        if !facts.hasUpdateKey || !facts.hasValidVersionFile { return .notReleaseSigned }
        if facts.isOnReadOnlyFileSystem { return .readOnlyVolume }
        if !facts.prefixIsOwnedRealDirectory || !facts.canReplacePrefix { return .folderNotWritable }
        if !facts.hasOnlyGestoEntries { return .notDedicatedFolder }
        return nil
    }

    /// Entries that a Gesto folder of its own may hold at the top: what `install-user.sh` copies there.
    public static let dedicatedEntries: Set<String> = ["bin", "share"]

    /// `true` if the folder is named `gesto` and its top level holds only `bin` and `share` (or nothing). `entries`
    /// is `nil` when the folder could not be read: that is never dedicated.
    public static func isDedicatedFolder(prefix: String, entries: [String]?) -> Bool {
        guard let entries else { return false }
        guard prefix.split(separator: "/").last == "gesto" else { return false }
        return entries.allSatisfy { dedicatedEntries.contains($0) }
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
