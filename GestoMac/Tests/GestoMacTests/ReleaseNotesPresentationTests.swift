import GestoCore
import Testing

@Suite("Release notes presentation (issue #266)")
struct ReleaseNotesPresentationTests {
    @Test("German texts are the ones of earlier versions")
    func germanTexts() {
        #expect(ReleaseNotesPresentation.buttonTitle == "Neuerungen")
        #expect(ReleaseNotesPresentation.windowTitle == "Neuerungen in Gesto")
        #expect(ReleaseNotesPresentation.closeTitle == "Fertig")
        #expect(ReleaseNotesPresentation.emptyText == "Keine Neuerungen gefunden.")
        #expect(ReleaseNotesPresentation.groupTitle(.improved) == "Verbessert")
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(ReleaseNotesPresentation.buttonTitle == "What's New")
            #expect(ReleaseNotesPresentation.windowTitle == "What's New in Gesto")
            #expect(ReleaseNotesPresentation.closeTitle == "Done")
            #expect(ReleaseNotesPresentation.emptyText == "No release notes found.")
            #expect(ReleaseNotesPresentation.groupTitle(.improved) == "Improved")
            #expect(ReleaseNotesPresentation.buttonSymbol == "sparkles")
        }
    }
}
