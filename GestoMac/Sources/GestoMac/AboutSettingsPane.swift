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

    static var unknownValue: String { Localization.text(de: "unbekannt", en: "unknown") }
    static var reportBugTitle: String { Localization.text(de: "Fehler melden", en: "Report a Bug") }
    static let reportBugSymbol = "ladybug"
    static var reportSecurityTitle: String { Localization.text(de: "Sicherheitsproblem melden", en: "Report a Security Issue") }
    static let reportSecuritySymbol = "lock.shield"
    static let starTitle = "Star on GitHub"
    static let starSymbol = "star"
    static var releaseNotesTitle: String { ReleaseNotesPresentation.buttonTitle }
    static let releaseNotesSymbol = ReleaseNotesPresentation.buttonSymbol
    static var privacySectionTitle: String { Localization.text(de: "Datenschutz", en: "Privacy") }
    static let privacySectionSymbol = "hand.raised"
    /// Not "erhebt keine Daten": on the Mac Gesto counts a local statistic (on by default), so the sentence says
    /// what is true: nothing is sent, and the statistic stays on the Mac. Linux has no statistic and says "erhebt keine".
    static var privacyText: String {
        Localization.text(
            de: "Gesto sendet keine Daten an einen Online-Dienst. Die Statistik bleibt auf dem Mac.",
            en: "Gesto sends no data to any online service. The statistics stay on the Mac."
        )
    }
    static var detailsTitle: String { Localization.text(de: "Ausnahmen und Details", en: "Exceptions and Details") }
    /// Names the update check by the titles of the tab and section it lives in, so the text cannot drift from them.
    static var updateExceptionText: String {
        Localization.text(
            de: "Einzige Ausnahme ist die Update-Prüfung unter \(SettingsTab.general.title) › \(UpdateCheckModel.sectionTitle). Sie ist standardmäßig aus und fragt eingeschaltet nur \(GitHubUpdateEndpoints.apiHost) nach der neuesten Version. Ein Update lädt Gesto nur, wenn du „Jetzt installieren“ drückst.",
            en: "The only exception is the update check under \(SettingsTab.general.title) › \(UpdateCheckModel.sectionTitle). It is off by default and, when on, only asks \(GitHubUpdateEndpoints.apiHost) for the latest version. Gesto downloads an update only when you press “Install Now”."
        )
    }
    static var searchMenuText: String {
        Localization.text(
            de: "Das Such-Menü gibt markierten Text erst nach deinem Klick auf einen Web-Eintrag an den Standardbrowser weiter. Gesto selbst stellt dabei keine Anfrage.",
            en: "The search menu passes selected text to the default browser only after you click a web entry. Gesto itself makes no request."
        )
    }
    /// Names the statistics switch by the titles of the tab and section it lives in, so the text cannot drift from them.
    static var statisticsText: String {
        Localization.text(
            de: "Die Statistik für Gesto Wrapped bleibt lokal und verlässt den Mac nie. Unter \(SettingsTab.general.title) › \(StatisticsSettingsModel.sectionTitle) lässt sie sich abschalten und löschen.",
            en: "The statistics for Gesto Wrapped stay local and never leave the Mac. You can turn them off and delete them under \(SettingsTab.general.title) › \(StatisticsSettingsModel.sectionTitle)."
        )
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
                    DisclosureGroup(isExpanded: $showsDetails) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(Self.updateExceptionText)
                            Text(Self.searchMenuText)
                            Text(Self.statisticsText)
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                    } label: {
                        // The whole header row opens the details, not only the disclosure triangle.
                        Text(Self.detailsTitle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                // The triangle animates on its own; a tap on the header needs the same animation.
                                withAnimation { showsDetails.toggle() }
                            }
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
