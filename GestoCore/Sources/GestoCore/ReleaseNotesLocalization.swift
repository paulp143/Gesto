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
