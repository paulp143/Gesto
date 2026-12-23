import GestoCore

/// The pages of the settings window in the order of the macOS sidebar (issue #342). Titles are the macOS ones.
/// The app menu and the permissions page of macOS do not exist on Linux: there is no app menu, and the input
/// rights are part of the general page.
public enum SettingsTab: CaseIterable, Sendable {
    case general, appearance, gestures, apps, searchMenu, blocked, about

    public var title: String {
        switch self {
        case .general: Localization.text(de: "Allgemein", en: "General")
        case .appearance: Localization.text(de: "Darstellung", en: "Appearance")
        case .gestures: Localization.text(de: "Gesten", en: "Gestures")
        case .apps: "Apps"
        case .searchMenu: Localization.text(de: "Such-Menü", en: "Search Menu")
        case .blocked: Localization.text(de: "Gesperrt", en: "Blocked")
        case .about: Localization.text(de: "Über Gesto", en: "About Gesto")
        }
    }

    /// The pages of the window; `blocked` only if the websites page is shown.
    public static func visible(showsBlocked: Bool) -> [SettingsTab] {
        allCases.filter { showsBlocked || $0 != .blocked }
    }

    /// The notebook position of `tab`, `nil` if it is not among `tabs`.
    public static func index(of tab: SettingsTab, in tabs: [SettingsTab]) -> Int? {
        tabs.firstIndex(of: tab)
    }
}
