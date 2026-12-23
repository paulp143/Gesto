import GestoCore

/// One program entry of the desktop, as the settings window read it (issue #347).
public struct InstalledProgram: Equatable, Sendable {
    public let desktopID: String
    public let name: String
    public let startupWMClass: String?
    public let executable: String?
    public let isShown: Bool

    public init(desktopID: String, name: String, startupWMClass: String?, executable: String?, isShown: Bool) {
        self.desktopID = desktopID
        self.name = name
        self.startupWMClass = startupWMClass
        self.executable = executable
        self.isShown = isShown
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
            guard LauncherApp(bundleIdentifier: identifier, name: name) != nil else { continue }
            let key = identifier.lowercased()
            if let existing = byKey[key], existing.source == .declared || source == .derived { continue }
            byKey[key] = AppChoice(
                name: name, identifier: identifier, source: source, isOpen: false, hasProfile: profileKeys.contains(key)
            )
        }
        return byKey.values.sorted { ($0.name.lowercased(), $0.identifier) < ($1.name.lowercased(), $1.identifier) }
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

    /// The identifier of a bundled profile this program belongs to, matched by class, entry id or executable name.
    private static func knownIdentifier(_ program: InstalledProgram, declared: String, _ bases: [BundledProfileBase]) -> String? {
        let executable = program.executable?.split(separator: "/").last.map(String.init) ?? ""
        let names = [declared, derived(program.desktopID), executable].map { $0.lowercased() }.filter { !$0.isEmpty }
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
