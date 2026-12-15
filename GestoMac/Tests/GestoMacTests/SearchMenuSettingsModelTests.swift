import Foundation
import GestoCore
import Testing

@MainActor
@Suite("Search menu settings model")
struct SearchMenuSettingsModelTests {
    private func makeModel() -> (SearchMenuSettingsModel, SettingsModel) {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        return (SearchMenuSettingsModel(settings: settings), settings)
    }

    private var defaultTitles: [String] {
        SearchMenuEntry.defaults.map(\.title)
    }

    // MARK: Rows

    @Test func rowsFollowTheSettingsOrder() {
        let (model, _) = makeModel()
        #expect(model.rows.map(\.title) == defaultTitles)
    }

    @Test func webRowsShowTheURLTemplateAndFixedRowsNone() {
        let (model, _) = makeModel()
        let google = model.rows.first { $0.id == "google" }
        #expect(google?.subtitle == "https://www.google.com/search?q=%s")
        #expect(google?.isFixed == false)
        #expect(model.rows.first { $0.id == "spotlight" }?.subtitle == nil)
        #expect(model.rows.first { $0.id == "spotlight" }?.isFixed == true)
    }

    // MARK: Adding

    @Test func addingAValidEntryCloses() {
        let (model, _) = makeModel()
        model.beginAdd()
        model.editorName = "Bing"
        model.editorURL = "https://www.bing.com/search?q=%s"
        #expect(model.submitEditor())
        #expect(!model.isEditorPresented)
        #expect(model.rows.contains { $0.title == "Bing" })
    }

    @Test func everyRefusedInputShowsItsMessage() {
        let cases: [(name: String, url: String, message: String)] = [
            ("", "https://a.example/?q=%s", "Bitte einen Namen eingeben."),
            (String(repeating: "n", count: 41), "https://a.example/?q=%s", "Der Name darf höchstens 40 Zeichen lang sein."),
            ("A", "", "Bitte eine Adresse eingeben."),
            ("A", "https://a.example/" + String(repeating: "x", count: 2048), "Die Adresse ist zu lang."),
            ("A", "https://a.example/", "Die Adresse braucht %s an der Stelle des Suchbegriffs."),
            ("A", "https:///?q=%s", "Die Adresse ist ungültig."),
            ("A", "ftp://a.example/?q=%s", "Nur http- und https-Adressen sind erlaubt."),
        ]
        for testCase in cases {
            let (model, _) = makeModel()
            model.beginAdd()
            model.editorName = testCase.name
            model.editorURL = testCase.url
            #expect(!model.submitEditor())
            #expect(model.isEditorPresented)
            #expect(model.editorError == testCase.message)
        }
    }

    @Test func addingToAFullListShowsTheLimit() {
        let (model, settings) = makeModel()
        // The defaults hold eight entries; eight more fill the list to sixteen.
        for index in 0..<8 {
            _ = settings.addSearchWebEntry(name: "W\(index)", urlTemplate: "https://w\(index).example/?q=%s", id: "w\(index)")
        }
        model.beginAdd()
        model.editorName = "Extra"
        model.editorURL = "https://e.example/?q=%s"
        #expect(!model.submitEditor())
        #expect(model.editorError == SearchMenuSettingsModel.listFullMessage)
    }

    // MARK: Editing and removing

    @Test func editingKeepsTheRowAndChangesItsName() {
        let (model, _) = makeModel()
        model.selectedID = "google"
        #expect(model.beginEdit())
        #expect(model.editorName == "Google")
        model.editorName = "Suche"
        #expect(model.submitEditor())
        #expect(model.rows.first?.title == "Suche")
        #expect(model.rows.first?.id == "google")
    }

    @Test func fixedEntriesCannotBeEditedOrRemoved() {
        let (model, _) = makeModel()
        model.selectedID = "spotlight"
        #expect(!model.canEdit)
        #expect(!model.canRemove)
        #expect(!model.beginEdit())
        #expect(!model.removeSelected())
        #expect(model.rows.contains { $0.id == "spotlight" })
    }

    @Test func removingTheSelectedWebEntry() {
        let (model, _) = makeModel()
        model.selectedID = "youtube"
        #expect(model.removeSelected())
        #expect(!model.rows.contains { $0.id == "youtube" })
        #expect(model.selectedID == nil)
    }

    // MARK: Moving and toggling

    @Test func moveUpAndDownStopAtTheEnds() {
        let (model, _) = makeModel()
        model.selectedID = "google"
        #expect(!model.canMoveUp)
        model.moveSelectedUp()
        #expect(model.rows.first?.id == "google")
        model.moveSelectedDown()
        #expect(Array(model.rows.map(\.id).prefix(2)) == ["duckduckgo", "google"])
        model.selectedID = "finder"
        #expect(!model.canMoveDown)
    }

    @Test func onMoveReordersTheRows() {
        let (model, _) = makeModel()
        model.move(fromOffsets: IndexSet(integer: 0), toOffset: 2)
        #expect(Array(model.rows.map(\.id).prefix(3)) == ["duckduckgo", "google", "wikipedia"])
    }

    @Test func togglingChangesOnlyTheEnabledFlag() {
        let (model, _) = makeModel()
        model.setEnabled(id: "youtube", false)
        #expect(model.rows.first { $0.id == "youtube" }?.isEnabled == false)
        #expect(model.rows.count == SearchMenuEntry.defaults.count)
    }

    @Test func resetRestoresTheDefaults() {
        let (model, _) = makeModel()
        #expect(!model.isModified)
        model.setEnabled(id: "google", false)
        #expect(model.isModified)
        model.resetToDefaults()
        #expect(!model.isModified)
        #expect(model.rows.map(\.title) == defaultTitles)
    }

    // MARK: Introduction

    @Test func introNamesTheBoundGesture() {
        let text = SearchMenuSettingsModel.intro(gestures: [Gesture(.down, .right)], enabled: true)
        #expect(text.contains("↓→"))
    }

    @Test func introExplainsAnUnboundMenu() {
        #expect(SearchMenuSettingsModel.intro(gestures: [], enabled: true) == SearchMenuSettingsModel.unboundHint)
    }

    @Test func introExplainsADisabledMenu() {
        let text = SearchMenuSettingsModel.intro(gestures: [Gesture(.down, .right)], enabled: false)
        #expect(text == SearchMenuSettingsModel.disabledHint)
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(SearchMenuSettingsModel.addTitle == "Add Search Engine")
            #expect(SearchMenuSettingsModel.cancelTitle == "Cancel")
            #expect(SearchMenuSettingsModel.footer.contains("never uses the clipboard"))
            #expect(SearchMenuSettingsModel.message(for: .emptyName) == "Please enter a name.")
            #expect(SearchMenuSettingsModel.inMenuLabel("Google") == "Google in the search menu")
            #expect(SearchMenuSettingsModel.intro(gestures: [.empty], enabled: false) == SearchMenuSettingsModel.disabledHint)
        }
    }
}
