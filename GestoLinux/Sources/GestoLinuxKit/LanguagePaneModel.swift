import GestoCore

/// State of the language section in the Linux General tab (issue #262). Pure, so it is tested on macOS too.
public struct LanguagePaneModel: Equatable, Sendable {
    public static let options: [LanguagePreference] = [.system, .german, .english]

    /// What this run started with.
    public let launchPreference: LanguagePreference
    /// The stored choice.
    public var preference: LanguagePreference

    public init(launchPreference: LanguagePreference, preference: LanguagePreference) {
        self.launchPreference = launchPreference
        self.preference = preference
    }

    /// Index in `options` for the drop-down.
    public var selectedIndex: Int { Self.options.firstIndex(of: preference) ?? 0 }

    /// The preference for a drop-down index; nil for an index out of range.
    public static func preference(at index: Int) -> LanguagePreference? {
        options.indices.contains(index) ? options[index] : nil
    }

    /// True when the stored choice differs from the one this run started with.
    public var needsRestart: Bool { preference != launchPreference }

    public var optionTitles: [String] { Self.options.map(LanguageSettingsTexts.optionTitle) }
}
