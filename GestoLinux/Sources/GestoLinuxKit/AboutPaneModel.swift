import GestoCore

/// Texts of the "Über Gesto" tab of the Linux settings window (issue #235). Pure, so the tab is tested without
/// GTK. The tab title, link titles, link hints and the privacy and search menu sentences equal the macOS
/// `AboutSettingsPane` literally; only the update and statistics sentences differ.
public enum AboutPaneModel {
    public static let tabTitle = "Über Gesto"
    public static let appName = "Gesto"
    public static let feedbackTitle = "Mitmachen"
    public static let reportBugTitle = "Fehler melden"
    public static let reportBugHint = "Öffnet die Vorlage für Fehlerberichte auf GitHub. Das Repo ist öffentlich: Trage keine privaten Daten wie Pfade, Hostnamen oder Geräte-IDs ein."
    public static let starTitle = "Star on GitHub"
    public static let starHint = "Öffnet das Repo von Gesto auf GitHub."
    public static let linksHint = "Die Links öffnen sich im Standardbrowser. Gesto selbst stellt dabei keine Anfrage."
    public static let privacyTitle = "Datenschutz"
    public static let privacyText = "Gesto erhebt keine Daten und sendet keine an einen Online-Dienst. Gesten und Einstellungen bleiben auf diesem Gerät."
    /// Names the update check by the title of the section it lives in, so the text cannot drift from it.
    public static let updateExceptionText = "Einzige Ausnahme ist die Update-Prüfung unter Allgemein › \(LinuxUpdatePaneModel.sectionTitle). Sie ist standardmäßig aus und fragt eingeschaltet nur \(GitHubUpdateEndpoints.apiHost) nach der neuesten Version. Die Anfrage stellt das Hilfsprogramm gesto-update. Bei einer .deb-Installation zeigt Gesto nur den apt-Befehl. Ein Update lädt Gesto nur nach „Jetzt installieren“."
    public static let searchMenuText = "Das Such-Menü gibt markierten Text erst nach deinem Klick auf einen Web-Eintrag an den Standardbrowser weiter. Gesto selbst stellt dabei keine Anfrage."
    public static let statisticsText = "Unter Linux erfasst Gesto keine Statistik."

    /// "Version 0.1.0" from the packaged version file; `GestoCore.version` for a missing or invalid file.
    public static func versionText(fileText: String?) -> String {
        "Version \(LinuxPaths.resolvedVersion(fileText: fileText))"
    }
}
