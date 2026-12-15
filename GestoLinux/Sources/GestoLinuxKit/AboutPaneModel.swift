import GestoCore

/// Texts of the "Über Gesto" tab of the Linux settings window (issue #235). Pure, so the tab is tested without
/// GTK. The tab title, button titles and search menu sentence equal the macOS `AboutSettingsPane` literally.
/// The privacy sentence differs on purpose (macOS keeps a local statistic and says so; Linux has none), and so
/// do the update and statistics sentences. The macOS tab folds the exceptions away; this tab shows them as one
/// compact paragraph (`detailsText`).
public enum AboutPaneModel {
    public static var tabTitle: String { Localization.text(de: "Über Gesto", en: "About Gesto") }
    public static let appName = "Gesto"
    public static var reportBugTitle: String { Localization.text(de: "Fehler melden", en: "Report a Bug") }
    public static var reportSecurityTitle: String {
        Localization.text(
            de: "Sicherheitsproblem melden",
            en: "Report a Security Issue"
        )
    }
    public static let starTitle = "Star on GitHub"
    public static var privacyTitle: String { Localization.text(de: "Datenschutz", en: "Privacy") }
    public static var privacyText: String {
        Localization.text(
            de: "Gesto erhebt keine Daten und sendet keine an einen Online-Dienst.",
            en: "Gesto collects no data and sends none to any online service."
        )
    }
    /// Names the update check by the title of the section it lives in, so the text cannot drift from it.
    public static var updateExceptionText: String {
        Localization.text(
            de: "Einzige Ausnahme ist die Update-Prüfung unter Allgemein › \(LinuxUpdatePaneModel.sectionTitle). Sie ist standardmäßig aus und fragt eingeschaltet nur \(GitHubUpdateEndpoints.apiHost) nach der neuesten Version. Die Anfrage stellt das Hilfsprogramm gesto-update. Bei einer .deb-Installation zeigt Gesto nur den apt-Befehl. Ein Update lädt Gesto nur nach „Jetzt installieren“.",
            en: "The only exception is the update check under General › \(LinuxUpdatePaneModel.sectionTitle). It is off by default and, when on, only asks \(GitHubUpdateEndpoints.apiHost) for the latest version. The gesto-update helper makes the request. For a .deb installation Gesto only shows the apt command. Gesto downloads an update only after “Install Now”."
        )
    }
    public static var searchMenuText: String {
        Localization.text(
            de: "Das Such-Menü gibt markierten Text erst nach deinem Klick auf einen Web-Eintrag an den Standardbrowser weiter. Gesto selbst stellt dabei keine Anfrage.",
            en: "The search menu passes selected text to the default browser only after you click a web entry. Gesto itself makes no request."
        )
    }
    public static var statisticsText: String {
        Localization.text(
            de: "Unter Linux erfasst Gesto keine Statistik.",
            en: "On Linux, Gesto records no statistics."
        )
    }

    /// The exceptions as one paragraph under the privacy sentence.
    public static let detailsText = "\(updateExceptionText) \(searchMenuText) \(statisticsText)"

    /// "Version 0.1.0" from the packaged version file; `GestoCore.version` for a missing or invalid file.
    public static func versionText(fileText: String?) -> String {
        "Version \(LinuxPaths.resolvedVersion(fileText: fileText))"
    }
}
