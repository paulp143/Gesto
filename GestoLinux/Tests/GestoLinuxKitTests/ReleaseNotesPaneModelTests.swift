import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Release notes pane model (issue #243)")
struct ReleaseNotesPaneModelTests {
    private func version(_ string: String) -> ReleaseVersion {
        guard let parsed = ReleaseVersion(string) else {
            preconditionFailure("test version \(string) is invalid")
        }
        return parsed
    }

    @Test("Texts equal the macOS texts word for word")
    func textsMatchMacOS() {
        #expect(ReleaseNotesPaneModel.buttonTitle == "Neuerungen")
        #expect(ReleaseNotesPaneModel.windowTitle == "Neuerungen in Gesto")
        #expect(ReleaseNotesPaneModel.closeTitle == "Fertig")
        #expect(ReleaseNotesPaneModel.emptyText == "Keine Neuerungen gefunden.")
    }

    @Test("Section and group titles")
    func sectionAndGroupTitles() {
        #expect(ReleaseNotesPaneModel.sectionTitle(version("0.1.2")) == "Version 0.1.2")
        #expect(ReleaseNotesPaneModel.groupTitle(.new) == "Neu")
        #expect(ReleaseNotesPaneModel.groupTitle(.improved) == "Verbessert")
        #expect(ReleaseNotesPaneModel.groupTitle(.fixed) == "Behoben")
    }

    @Test("An item gets a bullet in front")
    func itemText() {
        #expect(ReleaseNotesPaneModel.itemText("x") == "• x")
    }

    @Test("English texts follow the macOS texts too (issue #266)")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(ReleaseNotesPaneModel.buttonTitle == "What's New")
            #expect(ReleaseNotesPaneModel.windowTitle == "What's New in Gesto")
            #expect(ReleaseNotesPaneModel.closeTitle == "Done")
            #expect(ReleaseNotesPaneModel.emptyText == "No release notes found.")
            #expect(ReleaseNotesPaneModel.groupTitle(.fixed) == "Fixed")
            #expect(ReleaseNotesPaneModel.sectionTitle(version("0.1.2")) == "Version 0.1.2")
        }
    }
}
