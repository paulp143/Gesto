import GestoAgentProtocol
import GestoCore

/// One profile in the "Apps" tab (issues #172, #346).
public struct AppProfileRow: Equatable, Sendable {
    public let identifier: String
    public let name: String
    /// Created in the settings, not one that comes with Gesto or from a JSON file.
    public let isOwn: Bool
    /// A browser of the "Browser" group (1.7.0): a shipped or user profile of a browser identifier.
    public let isBrowser: Bool
    public let isEnabled: Bool
    /// The gestures differ from the default.
    public let isCustomized: Bool
    /// Anything differs from the default, also just switched off.
    public let canReset: Bool
    /// "Angepasst", "Aus", "Aus, angepasst" or empty.
    public let caption: String
    /// The gestures the profile has right now, in hint order.
    public let entries: [HelpBarRow]
    /// `false`: the settings cannot keep a change of this profile.
    public let isStorable: Bool
}

/// The rows of the "Apps" tab and what the profile buttons do. Deleted profiles are not listed.
public enum AppsPaneModel {
    /// The names of the profiles that come with Gesto; other profiles show their identifier.
    private static let names = [
        "brave-browser": "Brave",
        "chromium-browser": "Chromium",
        "chromium": "Chromium",
        "code": "Visual Studio Code",
        "com.microsoft.vscode": "Visual Studio Code",
        "firefox": "Firefox",
        "google-chrome": "Chrome",
    ]

    private static func name(of base: BundledProfileBase) -> String {
        if base.key == "org.gnome.nautilus" { return Localization.text(de: "Dateien", en: "Files") }
        return names[base.key] ?? base.bundleIdentifier
    }

    /// The rows of the "Browser" group and of the other apps, each in the order of `rows`.
    public static func groups(_ rows: [AppProfileRow]) -> (browsers: [AppProfileRow], others: [AppProfileRow]) {
        (rows.filter(\.isBrowser), rows.filter { !$0.isBrowser })
    }

    /// The profiles that come with Gesto or from a JSON file, in the order of `bases`, then the own ones.
    public static func rows(_ settings: GestoSettings, bases: [BundledProfileBase]) -> [AppProfileRow] {
        let bundled = bases.filter { !settings.isBundledProfileDeleted($0) }.map { base in
            let isEnabled = settings.isBundledProfileEnabled(base)
            let isCustomized = settings.appProfile(forBundleIdentifier: base.bundleIdentifier)?.bindingOverrides.isEmpty == false
            return AppProfileRow(
                identifier: base.bundleIdentifier,
                name: name(of: base),
                isOwn: false,
                isBrowser: BrowserTemplate.linux.isBundledBrowser(base.bundleIdentifier),
                isEnabled: isEnabled,
                isCustomized: isCustomized,
                canReset: settings.bundledProfileHasChanges(base),
                caption: caption(isEnabled: isEnabled, isCustomized: isCustomized),
                entries: entries(.bundledProfile(base), settings),
                isStorable: GestureScope.canStore(base.bundleIdentifier)
            )
        }
        let taken = Set(bases.map(\.key))
        let own = settings.appProfiles.filter { !taken.contains($0.key) && !$0.isDeleted }.map { profile in
            // A profile marked as a browser shows the browser template's gestures with its own ones on top (1.7.0).
            let scope: GestureScope
            if let marked = settings.ownBrowserBase(forBundleIdentifier: profile.bundleIdentifier, template: .linux) {
                scope = .bundledProfile(marked)
            } else {
                scope = .ownProfile(bundleIdentifier: profile.bundleIdentifier)
            }
            return AppProfileRow(
                identifier: profile.bundleIdentifier,
                name: profile.name,
                isOwn: true,
                isBrowser: profile.isBrowser,
                isEnabled: true,
                isCustomized: false,
                canReset: false,
                caption: "",
                entries: entries(scope, settings),
                isStorable: true
            )
        }
        return bundled + own
    }

    private static func caption(isEnabled: Bool, isCustomized: Bool) -> String {
        switch (isEnabled, isCustomized) {
        case (true, false): ""
        case (true, true): Localization.text(de: "Angepasst", en: "Customized")
        case (false, false): Localization.text(de: "Aus", en: "Off")
        case (false, true): Localization.text(de: "Aus, angepasst", en: "Off, customized")
        }
    }

    private static func entries(_ scope: GestureScope, _ settings: GestoSettings) -> [HelpBarRow] {
        scope.rows(settings)
            .filter { $0.state == .active || $0.state == .unavailable }
            .map { HelpBarRow(arrows: $0.arrows, label: $0.title) }
    }

    /// Where the gestures of the profile live; `nil` for an unknown or deleted one.
    public static func scope(for identifier: String, settings: GestoSettings, bases: [BundledProfileBase]) -> GestureScope? {
        if let base = base(identifier, bases) {
            return settings.isBundledProfileDeleted(base) ? nil : .bundledProfile(base)
        }
        guard let profile = settings.appProfile(forBundleIdentifier: identifier), !profile.isDeleted else { return nil }
        if let marked = settings.ownBrowserBase(forBundleIdentifier: identifier, template: .linux) {
            return .bundledProfile(marked)
        }
        return .ownProfile(bundleIdentifier: profile.bundleIdentifier)
    }

    /// Marks or unmarks an own profile as a browser (1.7.0). `false` for an unknown or deleted profile.
    @discardableResult
    public static func setIsBrowser(_ isBrowser: Bool, _ identifier: String, in settings: inout GestoSettings) -> Bool {
        settings.setAppProfileIsBrowser(isBrowser, bundleIdentifier: identifier)
    }

    /// A bundled profile stays gone (see `deleteBundledProfile`), an own one is removed.
    public static func delete(_ identifier: String, bases: [BundledProfileBase], in settings: inout GestoSettings) {
        settings.changeDroppingReleasedShortcuts { settings in
            if let base = base(identifier, bases) {
                settings.deleteBundledProfile(base)
            } else {
                settings.removeAppProfile(bundleIdentifier: identifier)
            }
        }
    }

    /// Back to the default, switched on.
    public static func reset(_ identifier: String, bases: [BundledProfileBase], in settings: inout GestoSettings) {
        guard let base = base(identifier, bases) else { return }
        settings.changeDroppingReleasedShortcuts { $0.resetBundledProfile(base) }
    }

    private static func base(_ identifier: String, _ bases: [BundledProfileBase]) -> BundledProfileBase? {
        bases.first { $0.key == identifier.lowercased() }
    }
}
