import GestoCore

/// Texts of the release notes window and its About button (issue #242), in German and English: the words come from
/// `ReleaseNotesTexts` (GestoCore), which Linux uses too (issue #266).
enum ReleaseNotesPresentation {
    static var buttonTitle: String { ReleaseNotesTexts.buttonTitle }
    static let buttonSymbol = "sparkles"
    static var windowTitle: String { ReleaseNotesTexts.windowTitle }
    static var closeTitle: String { ReleaseNotesTexts.closeTitle }
    static var emptyText: String { ReleaseNotesTexts.emptyText }

    static func sectionTitle(_ version: ReleaseVersion) -> String {
        ReleaseNotesTexts.sectionTitle(version)
    }

    static func groupTitle(_ kind: ReleaseNotesGroupKind) -> String {
        ReleaseNotesTexts.groupTitle(kind)
    }
}
