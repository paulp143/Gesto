import AppKit
import GestoCore
import SwiftUI

/// "Über Gesto" tab (issue #235): app icon, name and version, three buttons that open GitHub pages (bug form,
/// private security report, repository), and a short privacy statement with the exceptions folded away. The
/// buttons only hand a URL to the default browser; nothing here touches the network.
struct AboutSettingsPane: View {
    let version: AppVersionDetails
    let openURL: @MainActor (URL) -> Void
    /// Opens the release notes window with the whole history (issue #242). Changes no setting.
    let showReleaseNotes: @MainActor () -> Void

    /// The exceptions stay folded until the user opens them.
    @State private var showsDetails = false

    static let unknownValue = "unbekannt"
    static let reportBugTitle = "Fehler melden"
    static let reportBugSymbol = "ladybug"
    static let reportSecurityTitle = "Sicherheitsproblem melden"
    static let reportSecuritySymbol = "lock.shield"
    static let starTitle = "Star on GitHub"
    static let starSymbol = "star"
    static var releaseNotesTitle: String { ReleaseNotesPresentation.buttonTitle }
    static let releaseNotesSymbol = ReleaseNotesPresentation.buttonSymbol
    static let privacySectionTitle = "Datenschutz"
    static let privacySectionSymbol = "hand.raised"
    /// Not "erhebt keine Daten": on the Mac Gesto counts a local statistic (on by default), so the sentence says
    /// what is true: nothing is sent, and the statistic stays on the Mac. Linux has no statistic and says "erhebt keine".
    static let privacyText = "Gesto sendet keine Daten an einen Online-Dienst. Die Statistik bleibt auf dem Mac."
    static let detailsTitle = "Ausnahmen und Details"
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

    /// "Version 0.1.0 (482)"; "Version 0.1.0" without a build number; "Version unbekannt" without a version.
    static func versionLine(_ details: AppVersionDetails) -> String {
        let text = "Version \(valueText(details.version))"
        guard let build = details.build else { return text }
        return "\(text) (\(build))"
    }

    /// Opens the release notes window with the whole history (issue #242). Changes no setting.
    func openReleaseNotes() {
        showReleaseNotes()
    }

    /// Hands the bug form to the default browser.
    func reportBug() {
        openURL(ProjectLinks.bugReportURL)
    }

    /// Hands the private vulnerability report to the default browser, so a security problem never lands in a public issue.
    func reportSecurityProblem() {
        openURL(ProjectLinks.securityReportURL)
    }

    /// Hands the repository page to the default browser.
    func openRepository() {
        openURL(ProjectLinks.repositoryURL)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 6) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: 96, height: 96)
                        .accessibilityHidden(true)
                    Text(version.name)
                        .font(.largeTitle.bold())
                    Text(Self.versionLine(version))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Button { openReleaseNotes() } label: {
                        Label(Self.releaseNotesTitle, systemImage: Self.releaseNotesSymbol)
                    }
                    .buttonStyle(.bordered)
                }
                HStack(spacing: 12) {
                    Button { reportBug() } label: {
                        Label(Self.reportBugTitle, systemImage: Self.reportBugSymbol)
                    }
                    Button { reportSecurityProblem() } label: {
                        Label(Self.reportSecurityTitle, systemImage: Self.reportSecuritySymbol)
                    }
                    Button { openRepository() } label: {
                        Label(Self.starTitle, systemImage: Self.starSymbol)
                    }
                }
                .controlSize(.large)
                VStack(alignment: .leading, spacing: 8) {
                    SettingsSectionHeader(title: Self.privacySectionTitle, systemImage: Self.privacySectionSymbol)
                    Text(Self.privacyText)
                    DisclosureGroup(Self.detailsTitle, isExpanded: $showsDetails) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(Self.updateExceptionText)
                            Text(Self.searchMenuText)
                            Text(Self.statisticsText)
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: 440, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 32)
            .padding(.horizontal, 24)
        }
    }
}
