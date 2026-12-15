/// Checks the release notes for a release (issues #245, #266): every parser problem, plus a missing section for the
/// release, and for the pair of files the differences in structure.
public enum ReleaseNotesValidation {
    /// Problems of a pair of release notes files.
    public struct PairResult: Equatable, Sendable {
        public let german: [ReleaseNotesIssue]
        public let english: [ReleaseNotesIssue]
        public let parity: [ReleaseNotesIssue]

        public var isEmpty: Bool { german.isEmpty && english.isEmpty && parity.isEmpty }
    }

    /// Parse issues of the German file plus, with `release`, `.missingReleaseSection(release)` (line nil) if no valid
    /// section has that version.
    public static func issues(in text: String, release: ReleaseVersion?) -> [ReleaseNotesIssue] {
        issues(in: text, language: .german, release: release)
    }

    /// The same for a file read in `language`.
    public static func issues(in text: String, language: Language, release: ReleaseVersion?) -> [ReleaseNotesIssue] {
        validate(text, language: language, release: release).issues
    }

    /// Both files: each checked in its language (with `release`), then the structure of their valid sections.
    /// The comparison sees only the valid sections, so a section that a parse problem dropped from one file is also
    /// reported as a difference. The parse problem itself comes first in every report.
    public static func issues(german: String, english: String, release: ReleaseVersion?) -> PairResult {
        let germanResult = validate(german, language: .german, release: release)
        let englishResult = validate(english, language: .english, release: release)
        return PairResult(
            german: germanResult.issues,
            english: englishResult.issues,
            parity: ReleaseNotesParity.issues(german: germanResult.notes, english: englishResult.notes)
        )
    }

    private static func validate(
        _ text: String,
        language: Language,
        release: ReleaseVersion?
    ) -> (notes: ReleaseNotes, issues: [ReleaseNotesIssue]) {
        let result = ReleaseNotesParser.parse(text, language: language)
        var issues = result.issues
        if let release, !result.notes.sections.contains(where: { $0.version == release }) {
            issues.append(ReleaseNotesIssue(line: nil, reason: .missingReleaseSection(release)))
        }
        return (result.notes, issues)
    }
}
