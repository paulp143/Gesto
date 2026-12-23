import GestoCore

/// One program entry of the desktop, as the settings window read it (issue #347).
public struct InstalledProgram: Equatable, Sendable {
    public let desktopID: String
    public let name: String
    public let startupWMClass: String?
    public let executable: String?
    public let isShown: Bool
    /// With its arguments, which tell an entry that only runs another program (a web app, a game).
    public let commandLine: String?

    public init(desktopID: String, name: String, startupWMClass: String?, executable: String?, isShown: Bool,
                commandLine: String? = nil) {
        self.desktopID = desktopID
        self.name = name
        self.startupWMClass = startupWMClass
        self.executable = executable
        self.isShown = isShown
        self.commandLine = commandLine
    }
}

/// One app that can get a profile.
public struct AppChoice: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        /// The class of an open window.
        case window
        /// The class the program entry states.
        case declared
        /// Guessed from the program entry's id: it may not be the class of the app's windows.
        case derived
    }

    public let name: String
    public let identifier: String
    public let source: Source
    public let isOpen: Bool
    public let hasProfile: Bool
}

/// The apps offered for a new profile (issue #347): installed programs without duplicates, and under X11 the open
/// windows. Pure, so it is tested without a desktop.
public enum AppChoiceList {
    public static func choices(
        installed: [InstalledProgram], openWindowClasses: [String],
        settings: GestoSettings, bases: [BundledProfileBase]
    ) -> [AppChoice] {
        let profileKeys = profileKeys(settings, bases)
        var byKey: [String: AppChoice] = [:]
        var classes: [String: String] = [:]
        for window in openWindowClasses {
            let name = window.trimmingWhitespace()
            guard name.lowercased() != LinuxAppIdentity.settingsAppIdentifier,
                  LauncherApp(bundleIdentifier: name, name: name) != nil, classes[name.lowercased()] == nil else { continue }
            classes[name.lowercased()] = name
        }
        var claimed: Set<String> = []
        for program in installed where program.isShown {
            let name = program.name.trimmingWhitespace()
            guard !name.isEmpty else { continue }
            let declared = program.startupWMClass?.trimmingWhitespace() ?? ""
            var identifier = declared.isEmpty ? derived(program.desktopID) : declared
            var source: AppChoice.Source = declared.isEmpty ? .derived : .declared
            if let known = knownIdentifier(program, declared: declared, bases) {
                identifier = known
                source = .declared
            }
            // The class of an open window is the real one, better than anything the entry says.
            var isOpen = false
            if let window = matchingWindow(program, identifier: identifier, classes) {
                identifier = window.value
                source = .window
                isOpen = true
                claimed.insert(window.key)
            }
            guard LauncherApp(bundleIdentifier: identifier, name: name) != nil else { continue }
            let key = identifier.lowercased()
            if let existing = byKey[key], existing.isOpen || existing.source == .declared && !isOpen || source == .derived { continue }
            byKey[key] = AppChoice(
                name: name, identifier: identifier, source: source, isOpen: isOpen, hasProfile: profileKeys.contains(key)
            )
        }
        // Open apps without a program entry.
        for (key, window) in classes where !claimed.contains(key) && byKey[key] == nil {
            byKey[key] = AppChoice(
                name: window, identifier: window, source: .window, isOpen: true, hasProfile: profileKeys.contains(key)
            )
        }
        return byKey.values.sorted {
            ($0.isOpen ? 0 : 1, $0.name.lowercased(), $0.identifier) < ($1.isOpen ? 0 : 1, $1.name.lowercased(), $1.identifier)
        }
    }

    /// Those whose name or identifier contains `text`, without regard to case; all for a blank text.
    public static func matching(_ text: String, in choices: [AppChoice]) -> [AppChoice] {
        let query = text.trimmingWhitespace().lowercased()
        guard !query.isEmpty else { return choices }
        return choices.filter {
            $0.name.lowercased().contains(query) || $0.identifier.lowercased().contains(query)
        }
    }

    /// The desktop id without ".desktop"; a snap entry is "<snap>_<app>", and its windows use the app name.
    private static func derived(_ desktopID: String) -> String {
        var id = desktopID.hasSuffix(".desktop") ? String(desktopID.dropLast(".desktop".count)) : desktopID
        if let separator = id.firstIndex(of: "_") {
            id = String(id[id.index(after: separator)...])
        }
        return id
    }

    /// The open window of this program: its class is the identifier, the entry id, the executable or the class the
    /// entry states.
    private static func matchingWindow(
        _ program: InstalledProgram, identifier: String, _ classes: [String: String]
    ) -> (key: String, value: String)? {
        // An entry that states its class has windows of that class only, not those of the program it runs.
        let declared = program.startupWMClass?.trimmingWhitespace() ?? ""
        let others = declared.isEmpty ? [derived(program.desktopID), executableName(program)] : [declared]
        for name in [identifier] + others {
            let key = name.lowercased()
            if let window = classes[key] { return (key, window) }
        }
        return nil
    }

    /// Empty for an entry that runs another program with an address or as a web app: a game of a launcher or a web
    /// app of a browser is not that program.
    private static func executableName(_ program: InstalledProgram) -> String {
        let command = program.commandLine ?? ""
        if command.contains("://") || command.contains("--app") { return "" }
        return program.executable?.split(separator: "/").last.map(String.init) ?? ""
    }

    /// The identifier of a bundled profile this program belongs to, matched by class, entry id or executable name.
    private static func knownIdentifier(_ program: InstalledProgram, declared: String, _ bases: [BundledProfileBase]) -> String? {
        let others = declared.isEmpty ? [derived(program.desktopID), executableName(program)] : [declared]
        let names = others.map { $0.lowercased() }.filter { !$0.isEmpty }
        return names.lazy.compactMap { name in bases.first { $0.key == name }?.bundleIdentifier }.first
    }

    private static func profileKeys(_ settings: GestoSettings, _ bases: [BundledProfileBase]) -> Set<String> {
        let bundled = bases.filter { !settings.isBundledProfileDeleted($0) }.map(\.key)
        let own = settings.appProfiles.filter { !$0.isDeleted }.map(\.key)
        return Set(bundled + own)
    }
}

extension String {
    /// Without leading and trailing whitespace (Kit imports no Foundation).
    func trimmingWhitespace() -> String {
        String(drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }
}
