/// The release notes in two languages (issue #266). `ReleaseNotes.md` is German, `ReleaseNotes.en.md` English.
extension ReleaseNotesGroupKind {
    /// "Neu", "Verbessert", "Behoben" in German; "New", "Improved", "Fixed" in English.
    public func heading(in language: Language) -> String {
        switch (self, language) {
        case (.new, .german): "Neu"
        case (.improved, .german): "Verbessert"
        case (.fixed, .german): "Behoben"
        case (.new, .english): "New"
        case (.improved, .english): "Improved"
        case (.fixed, .english): "Fixed"
        }
    }

    /// "Neu/New": both names, for messages that are read for either file.
    var bothHeadings: String {
        "\(heading(in: .german))/\(heading(in: .english))"
    }

    /// The group whose heading in `language` is exactly `heading`; nil otherwise.
    public init?(heading: String, in language: Language) {
        guard let kind = Self.allCases.first(where: { $0.heading(in: language) == heading }) else { return nil }
        self = kind
    }
}

public enum ReleaseNotesLocalization {
    /// "ReleaseNotes.md" (German) or "ReleaseNotes.en.md" (English).
    public static func fileName(for language: Language) -> String {
        switch language {
        case .german: "ReleaseNotes.md"
        case .english: "ReleaseNotes.en.md"
        }
    }

    /// Text of the title line: "Neuerungen in Gesto" or "What's New in Gesto".
    public static func title(in language: Language) -> String {
        switch language {
        case .german: "Neuerungen in Gesto"
        case .english: "What's New in Gesto"
        }
    }

    /// The notes in `preferred` if `load(preferred)` returns at least one section, else the other language's notes if
    /// they have a section, else nil. `load` reads and parses the file of the given language (nil if it is missing or
    /// unreadable). It runs at most twice, and for the second language only if the first gave nothing.
    public static func choose(preferred: Language, load: (Language) -> ReleaseNotes?) -> ReleaseNotes? {
        if let notes = load(preferred), !notes.sections.isEmpty { return notes }
        let other: Language = preferred == .german ? .english : .german
        if let notes = load(other), !notes.sections.isEmpty { return notes }
        return nil
    }
}
