import Testing
@testable import GestoCore

@Suite("Action titles (issue #263)")
struct ActionTitlesTests {
    /// Titles that are the same in both languages: product and feature names.
    private static let sameInBothLanguages: Set<String> = ["Spotlight", "Screenshot", "Mission Control", "Play/Pause"]

    @Test(arguments: Language.allCases)
    func everyActionAndFunctionHasAnUniqueNonEmptyTitle(language: Language) {
        let actions = GestureAction.allCases.map { ActionTitles.title(for: $0, in: language) }
        let functions = SystemFunction.allCases.map { ActionTitles.title(for: $0, in: language) }
        #expect(actions.allSatisfy { !$0.isEmpty })
        #expect(functions.allSatisfy { !$0.isEmpty })
        #expect(Set(actions).count == actions.count)
        #expect(Set(functions).count == functions.count)
    }

    @Test func englishTitlesHaveNoUmlauts() {
        let umlauts = Set("äöüÄÖÜß")
        for action in GestureAction.allCases {
            #expect(!ActionTitles.title(for: action, in: .english).contains(where: umlauts.contains), "\(action)")
        }
        for function in SystemFunction.allCases {
            #expect(!ActionTitles.title(for: function, in: .english).contains(where: umlauts.contains), "\(function)")
        }
    }

    @Test func englishDiffersFromGermanExceptProductNames() {
        for action in GestureAction.allCases {
            let german = ActionTitles.title(for: action, in: .german)
            let english = ActionTitles.title(for: action, in: .english)
            if !Self.sameInBothLanguages.contains(german) {
                #expect(german != english, "\(action)")
            }
        }
        for function in SystemFunction.allCases {
            let german = ActionTitles.title(for: function, in: .german)
            let english = ActionTitles.title(for: function, in: .english)
            if !Self.sameInBothLanguages.contains(german) {
                #expect(german != english, "\(function)")
            }
        }
    }

    @Test("German titles are the ones of earlier versions", arguments: [
        (GestureAction.back, "Zurück"),
        (GestureAction.toggleSidebar, "Seitenleiste ein/aus"),
        (GestureAction.openGestoSettings, "Gesto-Einstellungen öffnen"),
        (GestureAction.find, "Suche in der App"),
    ])
    func germanSnapshot(action: GestureAction, title: String) {
        #expect(ActionTitles.title(for: action, in: .german) == title)
    }

    @Test("English titles", arguments: [
        (GestureAction.back, "Back"),
        (GestureAction.closeTab, "Close Tab"),
        (GestureAction.toggleSidebar, "Toggle Sidebar"),
        (GestureAction.openGestoSettings, "Open Gesto Settings"),
        (GestureAction.copy, "Copy"),
    ])
    func englishSnapshot(action: GestureAction, title: String) {
        #expect(ActionTitles.title(for: action, in: .english) == title)
    }

    @Test func systemFunctionsInBothLanguages() {
        #expect(ActionTitles.title(for: SystemFunction.toggleMute, in: .german) == "Ton aus/ein")
        #expect(ActionTitles.title(for: SystemFunction.toggleMute, in: .english) == "Mute On/Off")
        #expect(ActionTitles.title(for: SystemFunction.volumeUp, in: .english) == "Volume Up")
    }

    @Test func activateAppAndDisabledTitles() {
        #expect(ActionTitles.activateAppTitle(.finder, in: .german) == "App aktivieren: Finder")
        #expect(ActionTitles.activateAppTitle(.finder, in: .english) == "Activate App: Finder")
        #expect(ActionTitles.disabledTitle("Kopieren", in: .german) == "Kopieren (aus)")
        #expect(ActionTitles.disabledTitle("Copy", in: .english) == "Copy (off)")
    }

    @Test func boundActionTitles() throws {
        let keys = try #require(KeyCombination(key: "r", modifiers: [.command]))
        let custom = BoundAction.custom(CustomAction(title: "Reload Window", keys: keys))
        #expect(ActionTitles.title(for: custom, in: .english) == "Reload Window")
        #expect(ActionTitles.title(for: BoundAction.builtIn(.undo), in: .english) == "Undo")
        #expect(ActionTitles.title(for: BoundAction.system(.playPause), in: .german) == "Play/Pause")
        #expect(ActionTitles.title(for: BoundAction.activateApp(.finder), in: .english) == "Activate App: Finder")
    }

    @Test func defaultLanguageFollowsLocalization() {
        #expect(ActionTitles.title(for: GestureAction.copy) == "Kopieren")
        Localization.$override.withValue(.english) {
            #expect(ActionTitles.title(for: GestureAction.copy) == "Copy")
            #expect(ActionTitles.disabledTitle("Copy") == "Copy (off)")
        }
    }
}
