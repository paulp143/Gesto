import GestoCore

/// Texts of the Linux release notes window and its About button (issue #243). The words are the same as on
/// macOS (`ReleaseNotesPresentation`); a test checks them.
public enum ReleaseNotesPaneModel {
    public static let buttonTitle = "Neuerungen"
    public static let windowTitle = "Neuerungen in Gesto"
    public static let closeTitle = "Fertig"
    public static let emptyText = "Keine Neuerungen gefunden."

    public static func sectionTitle(_ version: ReleaseVersion) -> String {
        "Version \(version)"
    }

    public static func groupTitle(_ kind: ReleaseNotesGroupKind) -> String {
        kind.rawValue
    }

    /// One item with a bullet in front.
    public static func itemText(_ item: String) -> String {
        "• " + item
    }
}
