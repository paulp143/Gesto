import GestoCore

/// Texts of the Linux release notes window and its About button (issue #243), in German and English. The words come
/// from `ReleaseNotesTexts` (GestoCore), the same as on macOS (`ReleaseNotesPresentation`); a test checks them
/// (issue #266).
public enum ReleaseNotesPaneModel {
    public static var buttonTitle: String { ReleaseNotesTexts.buttonTitle }
    public static var windowTitle: String { ReleaseNotesTexts.windowTitle }
    public static var closeTitle: String { ReleaseNotesTexts.closeTitle }
    public static var emptyText: String { ReleaseNotesTexts.emptyText }

    public static func sectionTitle(_ version: ReleaseVersion) -> String {
        ReleaseNotesTexts.sectionTitle(version)
    }

    public static func groupTitle(_ kind: ReleaseNotesGroupKind) -> String {
        ReleaseNotesTexts.groupTitle(kind)
    }

    /// One item with a bullet in front.
    public static func itemText(_ item: String) -> String {
        "• " + item
    }
}
