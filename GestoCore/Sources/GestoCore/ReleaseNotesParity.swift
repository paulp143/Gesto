/// Compares the structure of the German and the English release notes (issue #266). The texts differ, but both files
/// must hold the same versions, the same groups per version and the same number of items per group.
public enum ReleaseNotesParity {
    /// Compares the valid sections of both files. All issues have line nil. Order: the German sections in file order
    /// (missing in English, different groups, different item counts), then the sections only the English file has.
    public static func issues(german: ReleaseNotes, english: ReleaseNotes) -> [ReleaseNotesIssue] {
        var issues: [ReleaseNotesIssue] = []
        func report(_ reason: ReleaseNotesIssue.Reason) {
            issues.append(ReleaseNotesIssue(line: nil, reason: reason))
        }

        // The parser never repeats a version, but `ReleaseNotes(sections:)` is public: the first section of a version
        // counts, and a repeated one must not trap.
        let englishByVersion = Dictionary(english.sections.map { ($0.version, $0) }, uniquingKeysWith: { first, _ in first })
        for section in german.sections {
            guard let counterpart = englishByVersion[section.version] else {
                report(.sectionOnlyIn(section.version, .german))
                continue
            }
            guard section.groups.map(\.kind) == counterpart.groups.map(\.kind) else {
                report(.groupsDiffer(section.version))
                continue
            }
            for (germanGroup, englishGroup) in zip(section.groups, counterpart.groups)
            where germanGroup.items.count != englishGroup.items.count {
                report(.itemCountDiffers(section.version, germanGroup.kind))
            }
        }

        let germanVersions = Set(german.sections.map(\.version))
        for section in english.sections where !germanVersions.contains(section.version) {
            report(.sectionOnlyIn(section.version, .english))
        }
        return issues
    }
}
