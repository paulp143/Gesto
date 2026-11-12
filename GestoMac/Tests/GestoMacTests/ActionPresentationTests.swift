import GestoCore
import Testing

@Suite("ActionPresentation")
struct ActionPresentationTests {
    @Test("German titles", arguments: [
        (GestureAction.back, "Zurück"),
        (GestureAction.undo, "Rückgängig"),
        (GestureAction.redo, "Wiederholen"),
        (GestureAction.closeWindow, "Fenster schließen"),
        (GestureAction.openSettings, "Einstellungen öffnen"),
    ])
    func germanTitles(_ action: GestureAction, _ title: String) {
        #expect(ActionPresentation.title(for: action) == title)
    }

    @Test("titles are distinct and non-empty")
    func titlesAreDistinctAndNonEmpty() {
        let titles = GestureAction.allCases.map(ActionPresentation.title(for:))
        #expect(titles.allSatisfy { !$0.isEmpty })
        #expect(Set(titles).count == titles.count)
    }
}
