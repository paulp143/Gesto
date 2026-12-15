import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("About pane (issue #235)")
struct AboutSettingsPaneTests {
    private let details = AppVersionDetails(name: "Gesto", version: "0.1.0", build: "482")

    private func pane(opened: OpenedURLs, showReleaseNotes: @escaping @MainActor () -> Void = {}) -> AboutSettingsPane {
        AboutSettingsPane(version: details, openURL: { opened.record($0) }, showReleaseNotes: showReleaseNotes)
    }

    @Test("Neuerungen shows the release notes and opens no URL (issue #242)")
    func releaseNotesButtonShowsNotes() {
        let opened = OpenedURLs()
        let counter = ReleaseNotesActionCounter()
        pane(opened: opened, showReleaseNotes: { counter.count += 1 }).openReleaseNotes()
        #expect(counter.count == 1)
        #expect(opened.urls.isEmpty)
        #expect(AboutSettingsPane.releaseNotesTitle == "Neuerungen")
        Localization.$override.withValue(.english) {
            #expect(AboutSettingsPane.releaseNotesTitle == "What's New")
        }
        #expect(AboutSettingsPane.releaseNotesSymbol == "sparkles")
    }

    @Test("Fehler melden opens the bug template")
    func reportBugOpensTheBugTemplate() {
        let opened = OpenedURLs()
        pane(opened: opened).reportBug()
        #expect(opened.urls == [ProjectLinks.bugReportURL])
    }

    @Test("Sicherheitsproblem melden opens the private vulnerability report, not a public issue")
    func reportSecurityOpensThePrivateReport() {
        let opened = OpenedURLs()
        pane(opened: opened).reportSecurityProblem()
        #expect(opened.urls == [ProjectLinks.securityReportURL])
        #expect(opened.urls.first?.path == "/paulp143/Gesto/security/advisories/new")
    }

    @Test("Star on GitHub opens the repository")
    func starOpensTheRepository() {
        let opened = OpenedURLs()
        pane(opened: opened).openRepository()
        #expect(opened.urls == [ProjectLinks.repositoryURL])
    }

    @Test("the links open only GitHub pages, never the API")
    func linksOpenOnlyGitHubPagesNeverTheAPI() {
        let opened = OpenedURLs()
        let about = pane(opened: opened)
        about.reportBug()
        about.reportSecurityProblem()
        about.openRepository()
        #expect(opened.urls.count == 3)
        #expect(opened.urls.allSatisfy { $0.host == "github.com" })
    }

    @Test("button titles")
    func buttonTitles() {
        #expect(AboutSettingsPane.reportBugTitle == "Fehler melden")
        #expect(AboutSettingsPane.reportSecurityTitle == "Sicherheitsproblem melden")
        #expect(AboutSettingsPane.starTitle == "Star on GitHub")
    }

    @Test("privacy text literal")
    func privacyTextLiteral() {
        #expect(AboutSettingsPane.privacyText == "Gesto sendet keine Daten an einen Online-Dienst. Die Statistik bleibt auf dem Mac.")
        #expect(AboutSettingsPane.detailsTitle == "Ausnahmen und Details")
    }

    @Test("the update text names only the API host and the general tab")
    func updateTextNamesOnlyTheAPIHostAndTheGeneralTab() {
        let text = AboutSettingsPane.updateExceptionText
        #expect(text == "Einzige Ausnahme ist die Update-Prüfung unter Allgemein › Updates. Sie ist standardmäßig aus und fragt eingeschaltet nur api.github.com nach der neuesten Version. Ein Update lädt Gesto nur, wenn du „Jetzt installieren“ drückst.")
        #expect(text.contains("Allgemein › Updates"))
        #expect(text.contains("api.github.com"))
    }

    @Test("search menu text literal")
    func searchMenuTextLiteral() {
        let text = AboutSettingsPane.searchMenuText
        #expect(text == "Das Such-Menü gibt markierten Text erst nach deinem Klick auf einen Web-Eintrag an den Standardbrowser weiter. Gesto selbst stellt dabei keine Anfrage.")
        #expect(text.contains("keine Anfrage"))
    }

    @Test("the statistics text points to the general tab")
    func statisticsTextPointsToGeneralStatistics() {
        let text = AboutSettingsPane.statisticsText
        #expect(text == "Die Statistik für Gesto Wrapped bleibt lokal und verlässt den Mac nie. Unter Allgemein › Statistik lässt sie sich abschalten und löschen.")
        #expect(text.contains("Allgemein › Statistik"))
    }

    @Test("missing version shows unbekannt")
    func missingVersionShowsUnbekannt() {
        #expect(AboutSettingsPane.valueText(nil) == "unbekannt")
        #expect(AboutSettingsPane.valueText("0.1.0") == "0.1.0")
    }

    @Test("the version line", arguments: [
        (AppVersionDetails(name: "Gesto", version: "0.1.0", build: "482"), "Version 0.1.0 (482)"),
        (AppVersionDetails(name: "Gesto", version: "0.1.0", build: nil), "Version 0.1.0"),
        (AppVersionDetails(name: "Gesto", version: nil, build: nil), "Version unbekannt"),
    ])
    func versionLine(_ details: AppVersionDetails, _ expected: String) {
        #expect(AboutSettingsPane.versionLine(details) == expected)
    }

    @Test("symbols exist")
    func symbolsExist() {
        // Read in the body: the pane constants are main-actor isolated, which `arguments:` cannot await.
        let names = [
            AboutSettingsPane.reportBugSymbol,
            AboutSettingsPane.reportSecuritySymbol,
            AboutSettingsPane.starSymbol,
            AboutSettingsPane.privacySectionSymbol,
        ]
        for name in names {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "missing symbol \(name)")
        }
    }

    @Test("building and laying out the pane opens nothing")
    func paneLaysOutWithoutSideEffects() {
        let opened = OpenedURLs()
        let host = NSHostingView(rootView: pane(opened: opened))
        host.frame = NSRect(x: 0, y: 0, width: 760, height: 600)
        host.layoutSubtreeIfNeeded()
        #expect(opened.urls.isEmpty)
    }
}

/// Counts calls of an action closure in tests.
@MainActor
final class ReleaseNotesActionCounter {
    var count = 0

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(AboutSettingsPane.reportBugTitle == "Report a Bug")
            #expect(AboutSettingsPane.privacySectionTitle == "Privacy")
            #expect(AboutSettingsPane.valueText(nil) == "unknown")
            #expect(AboutSettingsPane.versionLine(AppVersionDetails(name: "Gesto", version: nil, build: nil)) == "Version unknown")
            #expect(AboutSettingsPane.updateExceptionText.contains("General › Updates"))
            #expect(AboutSettingsPane.statisticsText.contains("under General › Statistics"))
        }
    }
}
