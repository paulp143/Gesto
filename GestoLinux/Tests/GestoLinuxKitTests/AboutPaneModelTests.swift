import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("AboutPaneModel (issue #235)")
struct AboutPaneModelTests {
    @Test("the tab title equals the macOS one")
    func tabTitleEqualsMacOS() {
        #expect(AboutPaneModel.tabTitle == "Über Gesto")
    }

    @Test("the shared texts equal the macOS texts literally")
    func sharedTextsEqualMacOSLiterally() {
        #expect(AboutPaneModel.reportBugTitle == "Fehler melden")
        #expect(AboutPaneModel.reportSecurityTitle == "Sicherheitsproblem melden")
        #expect(AboutPaneModel.starTitle == "Star on GitHub")
        #expect(AboutPaneModel.searchMenuText == "Das Such-Menü gibt markierten Text erst nach deinem Klick auf einen Web-Eintrag an den Standardbrowser weiter. Gesto selbst stellt dabei keine Anfrage.")
    }

    @Test("the privacy sentence says Gesto collects nothing, as Linux has no statistic")
    func privacyTextLiteral() {
        #expect(AboutPaneModel.privacyText == "Gesto erhebt keine Daten und sendet keine an einen Online-Dienst.")
    }

    @Test("the details paragraph holds the three sentences in order")
    func detailsTextHoldsTheThreeSentences() {
        #expect(AboutPaneModel.detailsText == "\(AboutPaneModel.updateExceptionText) \(AboutPaneModel.searchMenuText) \(AboutPaneModel.statisticsText)")
    }

    @Test("the version text reads the version file")
    func versionTextReadsTheVersionFile() {
        #expect(AboutPaneModel.versionText(fileText: "0.1.0\n") == "Version 0.1.0")
    }

    @Test("the version text falls back to the core version", arguments: [nil, "v0.1.0", "garbage", ""] as [String?])
    func versionTextFallsBackToTheCoreVersion(_ fileText: String?) {
        #expect(AboutPaneModel.versionText(fileText: fileText) == "Version \(GestoCore.version)")
    }

    @Test("the update text names the helper, apt and only the API host")
    func updateTextNamesTheHelperAptAndOnlyTheAPIHost() {
        let text = AboutPaneModel.updateExceptionText
        #expect(text == "Einzige Ausnahme ist die Update-Prüfung unter Allgemein › Updates. Sie ist standardmäßig aus und fragt eingeschaltet nur api.github.com nach der neuesten Version. Die Anfrage stellt das Hilfsprogramm gesto-update. Bei einer .deb-Installation zeigt Gesto nur den apt-Befehl. Ein Update lädt Gesto nur nach „Jetzt installieren“.")
        #expect(text.contains(GitHubUpdateEndpoints.apiHost))
        #expect(text.contains("gesto-update"))
        #expect(text.contains("apt"))
        #expect(text.contains("Allgemein › Updates"))
    }

    @Test("the statistics text says there is none")
    func statisticsTextSaysThereIsNone() {
        #expect(AboutPaneModel.statisticsText == "Unter Linux erfasst Gesto keine Statistik.")
    }
}
