import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("About pane (issue #235)")
struct AboutSettingsPaneTests {
    private let details = AppVersionDetails(name: "Gesto", version: "0.1.0", build: "482")

    private func pane(opened: OpenedURLs) -> AboutSettingsPane {
        AboutSettingsPane(version: details, openURL: { opened.record($0) })
    }

    @Test("Fehler melden opens the bug template")
    func reportBugOpensTheBugTemplate() {
        let opened = OpenedURLs()
        pane(opened: opened).reportBug()
        #expect(opened.urls == [ProjectLinks.bugReportURL])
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
        about.openRepository()
        #expect(opened.urls.count == 2)
        #expect(opened.urls.allSatisfy { $0.host == "github.com" })
    }

    @Test("privacy text literal")
    func privacyTextLiteral() {
        #expect(AboutSettingsPane.privacyText == "Gesto erhebt keine Daten und sendet keine an einen Online-Dienst. Gesten und Einstellungen bleiben auf diesem Gerät.")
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

    @Test("missing version and build show unbekannt")
    func missingVersionAndBuildShowUnbekannt() {
        #expect(AboutSettingsPane.valueText(nil) == "unbekannt")
        #expect(AboutSettingsPane.valueText("0.1.0") == "0.1.0")
    }

    @Test("section symbols exist")
    func sectionSymbolsExist() {
        // Read in the body: the pane constants are main-actor isolated, which `arguments:` cannot await.
        let names = [
            AboutSettingsPane.versionSectionSymbol,
            AboutSettingsPane.feedbackSectionSymbol,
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
