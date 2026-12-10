import GestoCore
import SwiftUI

/// "Über Gesto" tab (issue #235): name, version and build, links to the bug form and the repository, and
/// what Gesto does with data. The links only hand a URL to the default browser; nothing here touches the network.
struct AboutSettingsPane: View {
    let version: AppVersionDetails
    let openURL: @MainActor (URL) -> Void

    static let versionSectionSymbol = "info.circle"
    static let versionRowTitle = "Version"
    static let buildRowTitle = "Build"
    static let unknownValue = "unbekannt"
    static let feedbackSectionTitle = "Mitmachen"
    static let feedbackSectionSymbol = "bubble.left.and.bubble.right"
    static let reportBugTitle = "Fehler melden"
    static let reportBugHint = "Öffnet die Vorlage für Fehlerberichte auf GitHub. Das Repo ist öffentlich: Trage keine privaten Daten wie Pfade, Hostnamen oder Geräte-IDs ein."
    static let starTitle = "Star on GitHub"
    static let starHint = "Öffnet das Repo von Gesto auf GitHub."
    static let linksHint = "Die Links öffnen sich im Standardbrowser. Gesto selbst stellt dabei keine Anfrage."
    static let privacySectionTitle = "Datenschutz"
    static let privacySectionSymbol = "hand.raised"
    static let privacyText = "Gesto erhebt keine Daten und sendet keine an einen Online-Dienst. Gesten und Einstellungen bleiben auf diesem Gerät."
    /// Names the update check by the titles of the tab and section it lives in, so the text cannot drift from them.
    static var updateExceptionText: String {
        "Einzige Ausnahme ist die Update-Prüfung unter \(SettingsTab.general.title) › \(UpdateCheckModel.sectionTitle). Sie ist standardmäßig aus und fragt eingeschaltet nur \(GitHubUpdateEndpoints.apiHost) nach der neuesten Version. Ein Update lädt Gesto nur, wenn du „Jetzt installieren“ drückst."
    }
    static let searchMenuText = "Das Such-Menü gibt markierten Text erst nach deinem Klick auf einen Web-Eintrag an den Standardbrowser weiter. Gesto selbst stellt dabei keine Anfrage."
    /// Names the statistics switch by the titles of the tab and section it lives in, so the text cannot drift from them.
    static var statisticsText: String {
        "Die Statistik für Gesto Wrapped bleibt lokal und verlässt den Mac nie. Unter \(SettingsTab.general.title) › \(StatisticsSettingsModel.sectionTitle) lässt sie sich abschalten und löschen."
    }

    /// The value, or "unbekannt".
    static func valueText(_ value: String?) -> String {
        value ?? unknownValue
    }

    /// Hands the bug form to the default browser.
    func reportBug() {
        openURL(ProjectLinks.bugReportURL)
    }

    /// Hands the repository page to the default browser.
    func openRepository() {
        openURL(ProjectLinks.repositoryURL)
    }

    var body: some View {
        Form {
            Section {
                SettingsRow(Self.versionRowTitle) {
                    Text(Self.valueText(version.version)).textSelection(.enabled)
                }
                SettingsRow(Self.buildRowTitle) {
                    Text(Self.valueText(version.build)).textSelection(.enabled)
                }
            } header: {
                SettingsSectionHeader(title: version.name, systemImage: Self.versionSectionSymbol)
            }
            Section {
                Button(Self.reportBugTitle) { reportBug() }
                hint(Self.reportBugHint)
                Button(Self.starTitle) { openRepository() }
                hint(Self.starHint)
                hint(Self.linksHint)
            } header: {
                SettingsSectionHeader(title: Self.feedbackSectionTitle, systemImage: Self.feedbackSectionSymbol)
            }
            Section {
                hint(Self.privacyText)
                hint(Self.updateExceptionText)
                hint(Self.searchMenuText)
                hint(Self.statisticsText)
            } header: {
                SettingsSectionHeader(title: Self.privacySectionTitle, systemImage: Self.privacySectionSymbol)
            }
        }
        .formStyle(.grouped)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
    }
}
