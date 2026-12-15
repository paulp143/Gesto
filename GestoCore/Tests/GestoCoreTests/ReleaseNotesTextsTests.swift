import Testing
@testable import GestoCore

@Suite("Release notes window texts (issue #266)")
struct ReleaseNotesTextsTests {
    private func version(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    @Test func germanTexts() {
        #expect(ReleaseNotesTexts.buttonTitle == "Neuerungen")
        #expect(ReleaseNotesTexts.windowTitle == "Neuerungen in Gesto")
        #expect(ReleaseNotesTexts.closeTitle == "Fertig")
        #expect(ReleaseNotesTexts.emptyText == "Keine Neuerungen gefunden.")
        #expect(ReleaseNotesTexts.sectionTitle(version("0.1.2")) == "Version 0.1.2")
        #expect(ReleaseNotesTexts.groupTitle(.new) == "Neu")
        #expect(ReleaseNotesTexts.groupTitle(.improved) == "Verbessert")
        #expect(ReleaseNotesTexts.groupTitle(.fixed) == "Behoben")
    }

    @Test func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(ReleaseNotesTexts.buttonTitle == "What's New")
            #expect(ReleaseNotesTexts.windowTitle == "What's New in Gesto")
            #expect(ReleaseNotesTexts.closeTitle == "Done")
            #expect(ReleaseNotesTexts.emptyText == "No release notes found.")
            #expect(ReleaseNotesTexts.sectionTitle(version("0.1.2")) == "Version 0.1.2")
            #expect(ReleaseNotesTexts.groupTitle(.new) == "New")
            #expect(ReleaseNotesTexts.groupTitle(.improved) == "Improved")
            #expect(ReleaseNotesTexts.groupTitle(.fixed) == "Fixed")
        }
    }

    @Test func windowTitleIsTheTitleLineOfTheFile() {
        for language in Language.allCases {
            let title = Localization.$override.withValue(language) { ReleaseNotesTexts.windowTitle }
            #expect(title == ReleaseNotesLocalization.title(in: language))
        }
    }
}
