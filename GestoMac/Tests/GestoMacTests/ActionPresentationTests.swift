import GestoCore
import Testing

@Suite("ActionPresentation")
struct ActionPresentationTests {
    @Test("German titles", arguments: [
        (GestureAction.back, "Zurück"),
        (GestureAction.forward, "Vorwärts"),
        (GestureAction.undo, "Rückgängig"),
        (GestureAction.redo, "Wiederholen"),
        (GestureAction.closeTab, "Tab schließen"),
        (GestureAction.reopenTab, "Tab wieder öffnen"),
        (GestureAction.closeWindow, "Fenster schließen"),
        (GestureAction.hideApp, "App ausblenden"),
        (GestureAction.openSettings, "Einstellungen öffnen"),
        (GestureAction.quitApp, "App beenden"),
        (GestureAction.openAppMenu, "App-Menü öffnen"),
        (GestureAction.searchMenu, "Such-Menü öffnen"),
        (GestureAction.appFunctionMenu, "App-Funktionsmenü öffnen"),
        (GestureAction.newWindow, "Neues Fenster"),
        (GestureAction.save, "Speichern"),
        (GestureAction.saveAs, "Speichern unter"),
        (GestureAction.newFolder, "Neuer Ordner"),
        (GestureAction.rename, "Umbenennen"),
        (GestureAction.selectAll, "Alles auswählen"),
        (GestureAction.copy, "Kopieren"),
        (GestureAction.paste, "Einfügen"),
        (GestureAction.cut, "Ausschneiden"),
        (GestureAction.italic, "Kursiv"),
        (GestureAction.toggleSidebar, "Seitenleiste ein/aus"),
        (GestureAction.openHelp, "Hilfe-Fenster"),
        (GestureAction.spotlight, "Spotlight"),
        (GestureAction.find, "Suche in der App"),
        (GestureAction.switchApp, "App wechseln"),
        (GestureAction.screenshot, "Screenshot"),
        (GestureAction.openGestoSettings, "Gesto-Einstellungen öffnen"),
    ])
    func germanTitles(_ action: GestureAction, _ title: String) {
        #expect(ActionPresentation.title(for: action) == title)
    }

    @Test("bound actions use the built-in title or the profile title")
    func boundActionTitles() {
        #expect(ActionPresentation.title(for: BoundAction.builtIn(.undo)) == "Rückgängig")
        let reload = CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!)
        #expect(ActionPresentation.title(for: BoundAction.custom(reload)) == "Reload Window")
        #expect(ActionPresentation.title(for: BoundAction.activateApp(.finder)) == "App aktivieren: Finder")
        #expect(ActionPresentation.title(for: ActionReference.activateApp(.finder), userShortcuts: []) == "App aktivieren: Finder")
        #expect(ActionPresentation.feedbackLabel(for: .enabled(.activateApp(.finder))) == "App aktivieren: Finder")
        #expect(ActionPresentation.appUnavailableHint(.finder) == "App nicht verfügbar: Finder")
    }

    @Test("titles are distinct and non-empty")
    func titlesAreDistinctAndNonEmpty() {
        let titles = GestureAction.allCases.map(ActionPresentation.title(for:))
        #expect(titles.allSatisfy { !$0.isEmpty })
        #expect(Set(titles).count == titles.count)
    }

    @Test("German titles of the system functions", arguments: [
        (SystemFunction.volumeUp, "Lautstärke erhöhen"),
        (SystemFunction.volumeDown, "Lautstärke verringern"),
        (SystemFunction.toggleMute, "Ton aus/ein"),
        (SystemFunction.brightnessUp, "Helligkeit erhöhen"),
        (SystemFunction.brightnessDown, "Helligkeit verringern"),
        (SystemFunction.missionControl, "Mission Control"),
        (SystemFunction.playPause, "Play/Pause"),
    ])
    func systemFunctionTitles(_ function: SystemFunction, _ title: String) {
        #expect(ActionPresentation.title(for: function) == title)
        #expect(ActionPresentation.title(for: BoundAction.system(function)) == title)
    }

    @Test("system function titles are unique and differ from the action titles")
    func systemFunctionTitlesAreDistinct() {
        let system = SystemFunction.allCases.map { ActionPresentation.title(for: $0) }
        let actions = GestureAction.allCases.map { ActionPresentation.title(for: $0) }
        #expect(Set(system).count == system.count)
        #expect(Set(system).isDisjoint(with: actions))
    }

    @Test("ActionReference title and missingShortcutTitle")
    func actionReferenceTitles() {
        let keys = KeyCombination(key: "r", modifiers: [.command])!
        let userShortcut = UserShortcut(id: "custom-1", title: "Reload Tab", keys: keys)!
        let shortcuts = [userShortcut]

        #expect(ActionPresentation.title(for: .builtIn(.back), userShortcuts: shortcuts) == "Zurück")
        #expect(ActionPresentation.title(for: .system(.volumeUp), userShortcuts: shortcuts) == "Lautstärke erhöhen")
        #expect(ActionPresentation.title(for: .userShortcut(id: "custom-1"), userShortcuts: shortcuts) == "Reload Tab")
        #expect(ActionPresentation.title(for: .userShortcut(id: "unknown"), userShortcuts: shortcuts) == ActionPresentation.missingShortcutTitle)
        #expect(ActionPresentation.title(for: .profileShortcut(title: "Go Back"), userShortcuts: []) == "Go Back")
        #expect(ActionPresentation.missingShortcutTitle == "Unbekanntes Kürzel")
    }

    @Test("shortcutText for BoundAction")
    func shortcutTextForBoundAction() {
        #expect(ActionPresentation.shortcutText(for: .builtIn(.undo)) == "⌘Z")
        let keys = KeyCombination(key: "r", modifiers: [.control, .option, .command])!
        let custom = CustomAction(title: "Reload", keys: keys)
        #expect(ActionPresentation.shortcutText(for: .custom(custom)) == "⌃⌥⌘R")
        #expect(ActionPresentation.shortcutText(for: .system(.volumeUp)) == nil)
    }
}

@Suite("Hint text")
struct HintTextTests {
    @Test("hint lines join arrows and title")
    func hintTextJoinsArrowsAndTitle() {
        let undo = GestureBinding(gesture: Gesture(.up, .left), action: .builtIn(.undo))
        #expect(ActionPresentation.hintText(for: undo) == "↑← Rückgängig")

        let volume = GestureBinding(gesture: Gesture(.down, .up), action: .system(.volumeUp))
        #expect(ActionPresentation.hintText(for: volume) == "↓↑ Lautstärke erhöhen")

        let keys = KeyCombination(key: "t", modifiers: [.control, .option, .command])!
        let run = GestureBinding(gesture: Gesture(.right, .down), action: .custom(CustomAction(title: "Run in Terminal", keys: keys)))
        #expect(ActionPresentation.hintText(for: run) == "→↓ Run in Terminal")
    }
}

@Suite("Own shortcut hint")
struct OwnShortcutHintTests {
    @Test("the name of an own shortcut appears in the hint line")
    func userShortcutNameAppearsInHint() throws {
        let gesture = Gesture(.up, .down, .up)
        let keys = KeyCombination(key: "r", modifiers: [.command, .shift])!
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Neu laden", keys: keys, id: "s1")
        settings.setGlobalBinding(.userShortcut(id: "s1"), for: gesture, defaults: .globalDefaults)

        let action = try #require(settings.globalBindings(defaults: .globalDefaults).action(for: gesture))
        #expect(ActionPresentation.hintText(for: GestureBinding(gesture: gesture, action: action)) == "↑↓↑ Neu laden")
    }

    @Test func feedbackLabelForEveryResolution() {
        let confirmation = Gesture(.up, .down, .up, .right)
        #expect(ActionPresentation.feedbackLabel(for: .unbound) == nil)
        #expect(ActionPresentation.feedbackLabel(for: .enabled(.builtIn(.undo))) == "Rückgängig")
        #expect(ActionPresentation.feedbackLabel(for: .disabled(.undo)) == "Rückgängig (aus)")
        #expect(ActionPresentation.feedbackLabel(for: .awaitingConfirmation(confirmation)) == "App beenden")
        #expect(ActionPresentation.feedbackLabel(for: .confirmationCancelled) == "Beenden abgebrochen")
    }

    @Test func quitConfirmationPromptText() {
        #expect(ActionPresentation.quitConfirmationPrompt(Gesture(.up, .down, .up, .right)) == "Zum Beenden bestätigen: ↑↓↑→")
    }

    @Test("English titles and texts (issue #263)")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(ActionPresentation.title(for: GestureAction.back) == "Back")
            #expect(ActionPresentation.title(for: SystemFunction.volumeUp) == "Volume Up")
            #expect(ActionPresentation.feedbackLabel(for: .disabled(.copy)) == "Copy (off)")
            #expect(ActionPresentation.feedbackLabel(for: .confirmationCancelled) == "Quit cancelled")
            #expect(ActionPresentation.title(for: BoundAction.activateApp(.finder)) == "Activate App: Finder")
            #expect(ActionPresentation.appUnavailableHint(.finder) == "App not available: Finder")
            #expect(ActionPresentation.missingShortcutTitle == "Unknown Shortcut")
            #expect(ActionPresentation.quitConfirmationPrompt(Gesture(.up, .down)) == "Confirm to quit: ↑↓")
        }
    }
}
