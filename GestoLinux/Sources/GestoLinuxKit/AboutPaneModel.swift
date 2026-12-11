import GestoCore

/// Texts of the "Über Gesto" tab of the Linux settings window (issue #235). Pure, so the tab is tested without
/// GTK. The tab title, button titles and search menu sentence equal the macOS `AboutSettingsPane` literally.
/// The privacy sentence differs on purpose (macOS keeps a local statistic and says so; Linux has none), and so
/// do the update and statistics sentences. The macOS tab folds the exceptions away; this tab shows them as one
/// compact paragraph (`detailsText`).
public enum AboutPaneModel {
    public static let tabTitle = "Über Gesto"
    public static let appName = "Gesto"
    public static let reportBugTitle = "Fehler melden"
    public static let reportSecurityTitle = "Sicherheitsproblem melden"
    public static let starTitle = "Star on GitHub"
    public static let privacyTitle = "Datenschutz"
    public static let privacyText = "Gesto erhebt keine Daten und sendet keine an einen Online-Dienst."
    /// Names the update check by the title of the section it lives in, so the text cannot drift from it.
    public static let updateExceptionText = "Einzige Ausnahme ist die Update-Prüfung unter Allgemein › \(LinuxUpdatePaneModel.sectionTitle). Sie ist standardmäßig aus und fragt eingeschaltet nur \(GitHubUpdateEndpoints.apiHost) nach der neuesten Version. Die Anfrage stellt das Hilfsprogramm gesto-update. Bei einer .deb-Installation zeigt Gesto nur den apt-Befehl. Ein Update lädt Gesto nur nach „Jetzt installieren“."
    public static let searchMenuText = "Das Such-Menü gibt markierten Text erst nach deinem Klick auf einen Web-Eintrag an den Standardbrowser weiter. Gesto selbst stellt dabei keine Anfrage."
    public static let statisticsText = "Unter Linux erfasst Gesto keine Statistik."

    /// The exceptions as one paragraph under the privacy sentence.
    public static let detailsText = "\(updateExceptionText) \(searchMenuText) \(statisticsText)"

    /// "Version 0.1.0" from the packaged version file; `GestoCore.version` for a missing or invalid file.
    public static func versionText(fileText: String?) -> String {
        "Version \(LinuxPaths.resolvedVersion(fileText: fileText))"
    }
}
