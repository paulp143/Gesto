import GestoCore

/// Texts of the release notes window and its About button (issue #242). German, like the other UI texts.
enum ReleaseNotesPresentation {
    static let buttonTitle = "Neuerungen"
    static let buttonSymbol = "sparkles"
    static let windowTitle = "Neuerungen in Gesto"
    static let closeTitle = "Fertig"
    static let emptyText = "Keine Neuerungen gefunden."

    static func sectionTitle(_ version: ReleaseVersion) -> String {
        "Version \(version)"
    }

    static func groupTitle(_ kind: ReleaseNotesGroupKind) -> String {
        kind.rawValue
    }
}
