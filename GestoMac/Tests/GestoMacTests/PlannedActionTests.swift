import GestoCore
import Testing

@Suite("PlannedAction")
struct PlannedActionTests {
    @Test("ids are unique")
    func idsAreUnique() {
        let ids = PlannedAction.catalog.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test("no planned action is implemented yet")
    func noPlannedActionIsImplemented() {
        let implemented = Set(GestureAction.allCases.map(\.rawValue))
        #expect(Set(PlannedAction.catalog.map(\.id)).isDisjoint(with: implemented))
    }

    @Test("titles do not repeat implemented actions")
    func titlesDoNotRepeatImplementedActions() {
        let implemented = Set(GestureAction.allCases.map(ActionPresentation.title(for:)))
        #expect(Set(PlannedAction.catalog.map(\.title)).isDisjoint(with: implemented))
    }

    /// "App beenden" (⌘Q) is the built-in action `quitApp` (issue #77), so it must not appear as planned.
    @Test("quit app is left out")
    func quitAppIsLeftOut() {
        #expect(!PlannedAction.catalog.contains { $0.shortcutText == "⌘Q" || $0.id == "quitApp" })
    }

    @Test("titles are non-empty")
    func titlesAreNonEmpty() {
        #expect(PlannedAction.catalog.allSatisfy { !$0.title.isEmpty })
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(PlannedAction.catalog.map(\.title) == ["Toggle Full Screen", "Lock Screen", "Next Track"])
        }
    }
}
