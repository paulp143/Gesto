/// Texts of the release notes window and its About button on both platforms (issues #242, #243, #266). The window
/// chrome follows the UI language; the headings of the groups do too, whichever file the items come from.
public enum ReleaseNotesTexts {
    public static var buttonTitle: String {
        Localization.text(de: "Neuerungen", en: "What's New")
    }

    public static var windowTitle: String {
        ReleaseNotesLocalization.title(in: Localization.language)
    }

    public static var closeTitle: String {
        Localization.text(de: "Fertig", en: "Done")
    }

    public static var emptyText: String {
        Localization.text(de: "Keine Neuerungen gefunden.", en: "No release notes found.")
    }

    public static func sectionTitle(_ version: ReleaseVersion) -> String {
        "Version \(version)"
    }

    public static func groupTitle(_ kind: ReleaseNotesGroupKind) -> String {
        kind.heading(in: Localization.language)
    }
}
