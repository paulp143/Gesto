/// Checks ReleaseNotes.md for a release (issue #245): every parser problem, plus a missing section for the release.
public enum ReleaseNotesValidation {
    /// Parse issues plus, with `release`, `.missingReleaseSection(release)` (line nil) if no valid section has that version.
    public static func issues(in text: String, release: ReleaseVersion?) -> [ReleaseNotesIssue] {
        let result = ReleaseNotesParser.parse(text)
        var issues = result.issues
        if let release, !result.notes.sections.contains(where: { $0.version == release }) {
            issues.append(ReleaseNotesIssue(line: nil, reason: .missingReleaseSection(release)))
        }
        return issues
    }
}
