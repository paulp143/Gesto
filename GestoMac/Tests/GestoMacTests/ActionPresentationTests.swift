import GestoCore
import Testing

@Suite("ActionPresentation")
struct ActionPresentationTests {
    @Test("German titles", arguments: [
        (GestureAction.back, "Zurück"),
        (GestureAction.forward, "Vorwärts"),
        (GestureAction.undo, "Rückgängig"),
        (GestureAction.redo, "Wiederholen"),
        (GestureAction.closeWindow, "Fenster schließen"),
        (GestureAction.openSettings, "Einstellungen öffnen"),
        (GestureAction.openAppMenu, "App-Menü öffnen"),
    ])
    func germanTitles(_ action: GestureAction, _ title: String) {
        #expect(ActionPresentation.title(for: action) == title)
    }

    @Test("bound actions use the built-in title or the profile title")
    func boundActionTitles() {
        #expect(ActionPresentation.title(for: BoundAction.builtIn(.undo)) == "Rückgängig")
        let reload = CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!)
        #expect(ActionPresentation.title(for: BoundAction.custom(reload)) == "Reload Window")
    }

    @Test("titles are distinct and non-empty")
    func titlesAreDistinctAndNonEmpty() {
        let titles = GestureAction.allCases.map(ActionPresentation.title(for:))
        #expect(titles.allSatisfy { !$0.isEmpty })
        #expect(Set(titles).count == titles.count)
    }
}
