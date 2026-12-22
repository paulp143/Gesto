import GestoCore

/// Paths of the Linux layer after the XDG Base Directory specification. Pure: the environment is passed
/// in, so tests need no real home directory.
public enum LinuxPaths {
    /// Absolute XDG_CONFIG_HOME, else absolute $HOME + "/.config"; plus "/gesto". `nil` without an absolute base.
    public static func configDirectory(environment: [String: String]) -> String? {
        configHome(environment).map { $0 + "/gesto" }
    }

    /// Same base, "/autostart/gesto.desktop".
    public static func autostartFile(environment: [String: String]) -> String? {
        configHome(environment).map { $0 + "/autostart/gesto.desktop" }
    }

    /// configDirectory + "/profiles": the user's own app profiles (JSON drop-in folder).
    public static func userProfilesDirectory(environment: [String: String]) -> String? {
        configDirectory(environment: environment).map { $0 + "/profiles" }
    }

    /// Absolute $XDG_RUNTIME_DIR + "/gesto.lock", else configDirectory + "/gesto.lock".
    public static func runtimeLockFile(environment: [String: String]) -> String? {
        if let runtime = absolute(environment["XDG_RUNTIME_DIR"]) {
            return runtime + "/gesto.lock"
        }
        return configDirectory(environment: environment).map { $0 + "/gesto.lock" }
    }

    /// Absolute $GESTO_DATA_DIR, else <directory of executablePath> + "/../share/gesto" (not normalized).
    public static func dataDirectory(environment: [String: String], executablePath: String) -> String {
        if let override = absolute(environment["GESTO_DATA_DIR"]) {
            return override
        }
        return directory(of: executablePath) + "/../share/gesto"
    }

    /// Absolute $XDG_RUNTIME_DIR + "/gesto-update.sock": the socket of the update hub in the agent (issue #207).
    /// `nil` without an absolute runtime directory; there is no fallback, because the socket must live in a
    /// folder that only this user can enter.
    public static func updateSocket(environment: [String: String]) -> String? {
        absolute(environment["XDG_RUNTIME_DIR"]).map { $0 + "/gesto-update.sock" }
    }

    /// Absolute $XDG_RUNTIME_DIR + "/gesto-shell.sock": the socket the GNOME Shell extension connects to. `nil`
    /// without an absolute runtime directory, for the same reason as `updateSocket`.
    public static func shellSocket(environment: [String: String]) -> String? {
        absolute(environment["XDG_RUNTIME_DIR"]).map { $0 + "/gesto-shell.sock" }
    }

    public static let gnomeExtensionUUID = "gesto@paulp143.github.io"

    /// Where GNOME Shell looks for the user's copy of the extension: absolute $XDG_DATA_HOME, else absolute
    /// $HOME + "/.local/share"; plus "/gnome-shell/extensions/<uuid>". `nil` without an absolute base.
    public static func gnomeExtensionDirectory(environment: [String: String]) -> String? {
        let data = absolute(environment["XDG_DATA_HOME"]) ?? absolute(environment["HOME"]).map { $0 + "/.local/share" }
        return data.map { $0 + "/gnome-shell/extensions/" + gnomeExtensionUUID }
    }

    /// Path to the public key of the running install (`<directory>/../share/gesto/update-key.gpg`), or `nil`
    /// for an unsafe path. The environment is deliberately not consulted: a key from elsewhere must not
    /// be able to vouch for an update.
    public static func updateKeyFile(executablePath: String) -> String? {
        guard isSafeAbsoluteExecutablePath(executablePath) else { return nil }
        return dataDirectory(environment: [:], executablePath: executablePath) + "/update-key.gpg"
    }

    /// The fingerprint of the update key (`share/gesto/update-key.fingerprint`, issue #209): the signer must be this key.
    public static func updateFingerprintFile(executablePath: String) -> String? {
        guard isSafeAbsoluteExecutablePath(executablePath) else { return nil }
        return dataDirectory(environment: [:], executablePath: executablePath) + "/update-key.fingerprint"
    }

    /// The install prefix of an executable: `/x/bin/gesto-update` gives `/x`. `nil` unless the path is safe
    /// and its folder is named `bin`.
    public static func installPrefix(executablePath: String) -> String? {
        guard isSafeAbsoluteExecutablePath(executablePath) else { return nil }
        let binDirectory = directory(of: executablePath)
        guard binDirectory.hasSuffix("/bin") else { return nil }
        let prefix = String(binDirectory.dropLast(4))
        return prefix.isEmpty ? "/" : prefix
    }

    /// Directory of `path` + "/" + name.
    public static func sibling(_ name: String, ofExecutable path: String) -> String {
        directory(of: path) + "/" + name
    }

    /// `true` if `path` starts with `/` and holds no Unicode control, format or line-separator scalars.
    public static func isSafeAbsoluteExecutablePath(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return false }
        return !path.unicodeScalars.contains { scalar in
            scalar.properties.generalCategory == .control
                || scalar.properties.generalCategory == .format
                || scalar.value == 0x2028
                || scalar.value == 0x2029
        }
    }

    /// Path to the packaged `version` file (`<directory>/../share/gesto/version`), or `nil` if `executablePath`
    /// is relative or contains control/format characters.
    public static func versionFile(executablePath: String) -> String? {
        guard isSafeAbsoluteExecutablePath(executablePath) else { return nil }
        return dataDirectory(environment: [:], executablePath: executablePath) + "/version"
    }

    /// Packaged release notes for `language`, next to the version file (`<directory>/../share/gesto/ReleaseNotes.md`
    /// for German, `ReleaseNotes.en.md` for English), or `nil` for an unsafe or relative `executablePath`
    /// (issues #243, #266).
    public static func releaseNotesFile(executablePath: String, language: Language) -> String? {
        guard isSafeAbsoluteExecutablePath(executablePath) else { return nil }
        return dataDirectory(environment: [:], executablePath: executablePath)
            + "/" + ReleaseNotesLocalization.fileName(for: language)
    }

    /// Last release notes version the user has seen: "release-notes-seen" in the config folder (issue #243).
    public static func releaseNotesStateFile(environment: [String: String]) -> String? {
        configDirectory(environment: environment).map { $0 + "/release-notes-seen" }
    }

    /// The file that says that Gesto switched the accessibility services on for the website list (issue #336):
    /// "accessibility-enabled-by-gesto" in the config folder. Only its existence matters.
    public static func accessibilityStateFile(environment: [String: String]) -> String? {
        configDirectory(environment: environment).map { $0 + "/accessibility-enabled-by-gesto" }
    }

    /// Trims `fileText` and returns it if it is a valid `X.Y.Z` release version; otherwise returns `fallback`.
    public static func resolvedVersion(fileText: String?, fallback: String = GestoCore.version) -> String {
        releaseVersion(fileText: fileText).map(\.description) ?? fallback
    }

    /// The trimmed `fileText` as a release version; `nil` for no text, a `v` prefix or anything but `X.Y.Z`.
    public static func releaseVersion(fileText: String?) -> ReleaseVersion? {
        guard let fileText else { return nil }
        let trimmed = fileText.trimmingAsciiWhitespace()
        return trimmed.hasPrefix("v") ? nil : ReleaseVersion(trimmed)
    }

    private static func configHome(_ environment: [String: String]) -> String? {
        if let configHome = absolute(environment["XDG_CONFIG_HOME"]) {
            return configHome
        }
        return absolute(environment["HOME"]).map { $0 + "/.config" }
    }

    /// The value without trailing slashes if it is an absolute path; relative values are ignored (XDG).
    private static func absolute(_ value: String?) -> String? {
        guard let value, value.hasPrefix("/") else { return nil }
        var trimmed = Substring(value)
        while trimmed.count > 1, trimmed.hasSuffix("/") { trimmed = trimmed.dropLast() }
        return String(trimmed)
    }

    private static func directory(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return "." }
        return slash == path.startIndex ? "/" : String(path[..<slash])
    }
}

/// Desktop entries (freedesktop.org Desktop Entry Specification) for autostart and the app menu.
public enum DesktopEntry {
    /// Autostart entry; `nil` if `executablePath` is not absolute or contains control characters.
    public static func autostart(executablePath: String) -> String? {
        guard let exec = execValue(executablePath) else { return nil }
        return """
            [Desktop Entry]
            Type=Application
            Name=Gesto
            Comment=Mouse gestures
            Exec=\(exec)
            Icon=input-mouse
            X-GNOME-Autostart-enabled=true
            NoDisplay=true

            """
    }

    /// Launcher entry for the settings window (Name "Gesto Einstellungen", StartupWMClass gesto-settings).
    public static func settingsLauncher(executablePath: String) -> String? {
        guard let exec = execValue(executablePath) else { return nil }
        return """
            [Desktop Entry]
            Type=Application
            Name=Gesto Einstellungen
            Exec=\(exec)
            Icon=input-mouse
            Categories=Settings;
            StartupWMClass=\(LinuxAppIdentity.settingsAppIdentifier)

            """
    }

    /// Application-menu entry "Gesto" that starts the daemon (issue #252). `nil` if `executablePath` cannot be
    /// quoted safely (same rules as `settingsLauncher`). No StartupWMClass: the daemon has no window.
    /// StartupNotify=false avoids a busy cursor while the daemon starts.
    public static func daemonLauncher(executablePath: String) -> String? {
        guard let exec = execValue(executablePath) else { return nil }
        return """
            [Desktop Entry]
            Type=Application
            Name=Gesto
            Comment=Mausgesten in jeder App
            Exec=\(exec)
            Icon=input-mouse
            Terminal=false
            StartupNotify=false
            Categories=Utility;
            Keywords=Mausgesten;Gesten;Maus;

            """
    }

    /// `true` if `text` has an `Exec=` line equal to the quoted path of `executablePath`.
    public static func isGestoAutostart(_ text: String, executablePath: String) -> Bool {
        guard let exec = execValue(executablePath) else { return false }
        return text.split(separator: "\n").contains { $0 == "Exec=" + exec }
    }

    /// The path as one quoted Exec argument. Inside the quotes `"`, `` ` ``, `$` and `\` get a backslash;
    /// the value is a "string" key, so every backslash is escaped once more. `%` starts field codes and is
    /// doubled.
    static func execValue(_ path: String) -> String? {
        guard path.hasPrefix("/"), !path.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7f }) else {
            return nil
        }
        var quoted = ""
        for character in path {
            switch character {
            case "\"", "`", "$": quoted += "\\" + String(character)
            case "\\": quoted += "\\\\"
            case "%": quoted += "%%"
            default: quoted.append(character)
            }
        }
        // String-level escaping of the backslashes added above (and of literal ones).
        let stringEscaped = quoted.replacingBackslashes()
        return "\"" + stringEscaped + "\""
    }
}

private extension String {
    func replacingBackslashes() -> String {
        var result = ""
        for character in self {
            if character == "\\" { result += "\\\\" } else { result.append(character) }
        }
        return result
    }

    func trimmingAsciiWhitespace() -> String {
        var slice = Substring(self)
        while let first = slice.first, first == " " || first == "\t" || first == "\n" || first == "\r" {
            slice = slice.dropFirst()
        }
        while let last = slice.last, last == " " || last == "\t" || last == "\n" || last == "\r" {
            slice = slice.dropLast()
        }
        return String(slice)
    }
}
