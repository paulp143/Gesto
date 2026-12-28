import GestoCore
import Testing

@Suite("Tutorial presentation")
struct TutorialPresentationTests {
    @Test("Progress text")
    func progressText() {
        #expect(TutorialPresentation.progressText(stepNumber: 1, stepCount: 3) == "Schritt 1 von 3")
    }

    @Test("Step titles")
    func stepTitles() {
        #expect(TutorialPresentation.title(for: .basicGestures) == "Grundgesten")
        #expect(TutorialPresentation.title(for: .appMenu) == "App-Menü")
        #expect(TutorialPresentation.title(for: .settings) == "Einstellungen")
    }

    @Test("Header title welcomes on the first step only")
    func headerTitle() {
        #expect(TutorialPresentation.headerTitle(for: .basicGestures) == "Willkommen bei Gesto")
        #expect(TutorialPresentation.headerTitle(for: .appMenu) == "App-Menü")
        #expect(TutorialPresentation.headerTitle(for: .settings) == "Einstellungen")
    }

    @Test("Every step has a symbol", arguments: TutorialStep.allCases)
    func stepSymbols(_ step: TutorialStep) {
        #expect(!TutorialPresentation.systemImage(for: step).isEmpty)
    }

    @Test("Exercise symbols: only the any-gesture fallback has a SF Symbol, gestures use the HUD glyph")
    func exerciseSymbols() {
        #expect(TutorialPresentation.systemImage(for: .anyGesture) == "hand.draw")
        #expect(TutorialPresentation.systemImage(for: .direction(.right)) == nil)
        #expect(TutorialPresentation.systemImage(for: .direction(.left)) == nil)
        #expect(TutorialPresentation.systemImage(for: .direction(.up)) == nil)
        #expect(TutorialPresentation.systemImage(for: .direction(.down)) == nil)
        #expect(TutorialPresentation.systemImage(for: .action(.undo, Gesture(.up, .left))) == nil)
    }

    @Test("Every basic exercise with a gesture has a HUD glyph")
    func basicExercisesHaveGlyphs() throws {
        let exercises = TutorialExercise.basicGestures(back: Gesture(.left), undo: Gesture(.up, .left))
        for exercise in exercises {
            let gesture = try #require(exercise.expectedGesture)
            #expect(HUDGestureSymbol.image(for: gesture) != nil)
        }
    }

    @Test("Explanations are non-empty", arguments: TutorialStep.allCases)
    func explanationsAreNonEmpty(_ step: TutorialStep) {
        #expect(!TutorialPresentation.explanation(for: step).isEmpty)
    }

    @Test("Settings step names the global gesture action, not a fixed gesture")
    func settingsStepNamesTheGlobalGesture() {
        let text = TutorialPresentation.explanation(for: .settings)
        #expect(text.contains("Gesto-Einstellungen öffnen"))
        // The default gesture is →↓←↑ and users can rebind it, so no arrows are quoted.
        #expect(!text.contains("↑↓"))
    }

    @Test("Symbols")
    func symbols() {
        #expect(TutorialPresentation.symbol(for: .direction(.right)) == "→")
        #expect(TutorialPresentation.symbol(for: .action(.undo, Gesture(.up, .left))) == "↑←")
        #expect(TutorialPresentation.symbol(for: .anyGesture) == "Rechtsklick ziehen")
    }

    @Test("Checklist titles")
    func checklistTitles() {
        #expect(TutorialPresentation.checklistTitle(for: .direction(.right)) == "Nach rechts →")
        #expect(TutorialPresentation.checklistTitle(for: .action(.back, Gesture(.left))) == "Zurück ←")
        #expect(TutorialPresentation.checklistTitle(for: .action(.undo, Gesture(.up, .left))) == "Rückgängig ↑←")
    }

    @Test("Checklist names leave the gesture to the glyph")
    func checklistNames() {
        #expect(TutorialPresentation.checklistName(for: .direction(.right)) == "Nach rechts")
        #expect(TutorialPresentation.checklistName(for: .action(.back, Gesture(.left))) == "Zurück")
        #expect(TutorialPresentation.checklistName(for: .action(.undo, Gesture(.up, .left))) == "Rückgängig")
        #expect(TutorialPresentation.checklistName(for: .anyGesture, trigger: .secondaryButtonDrag) == "Rechtsklick ziehen")
    }

    @Test("Instruction names the action")
    func instructionNamesTheAction() {
        let text = TutorialPresentation.instruction(for: .action(.back, Gesture(.left)))
        #expect(text.contains("Zurück"))
        #expect(text.contains("←"))
    }

    @Test("Hints only for failed attempts")
    func hintsOnlyForFailures() {
        #expect(TutorialPresentation.hint(for: .accepted(.anyGesture, drawn: Gesture(.up)), expected: nil) == nil)
        #expect(TutorialPresentation.hint(for: .interrupted, expected: .anyGesture) == nil)
        #expect(TutorialPresentation.hint(for: .ignored, expected: nil) == nil)
        #expect(TutorialPresentation.hint(for: .noGesture, expected: .anyGesture) != nil)
        #expect(TutorialPresentation.hint(for: .tooManyDirections, expected: .anyGesture) != nil)
    }

    @Test("Wrong gesture hint names both arrows")
    func wrongGestureHintNamesBothArrows() throws {
        let text = try #require(TutorialPresentation.hint(
            for: .wrongGesture(Gesture(.down)),
            expected: .direction(.up)
        ))
        #expect(text.contains("↓"))
        #expect(text.contains("↑"))
    }

    @Test("Wrong gesture without an expectation has no hint")
    func wrongGestureWithoutExpectationHasNoHint() {
        #expect(TutorialPresentation.hint(for: .wrongGesture(Gesture(.down)), expected: nil) == nil)
    }

    @Test("Confirmation names the drawn gesture")
    func confirmationNamesTheDrawnGesture() {
        let text = TutorialPresentation.confirmation(for: .accepted(.anyGesture, drawn: Gesture(.up, .left)))
        #expect(text?.contains("↑←") == true)
        #expect(TutorialPresentation.confirmation(for: .noGesture) == nil)
    }

    @Test("Continue button title")
    func continueButtonTitle() {
        #expect(TutorialPresentation.continueButtonTitle(isLastStep: true) == "Fertig")
        #expect(TutorialPresentation.continueButtonTitle(isLastStep: false) == "Weiter")
    }

    @Test("Accessibility labels")
    func accessibilityLabels() {
        #expect(TutorialPresentation.accessibilityLabel(for: .direction(.left)) == "nach links")
        #expect(TutorialPresentation.accessibilityLabel(for: .anyGesture) == "Rechtsklick ziehen")
    }

    @Test func tutorialNamesTheChosenTrigger() throws {
        let key = GestureTrigger(key: try #require(TriggerKey(code: 105, label: "F13")))
        #expect(TutorialPresentation.symbol(for: .anyGesture, trigger: key) == "F13 halten")
        #expect(TutorialPresentation.instruction(for: .anyGesture, trigger: key)
            == "Zeichne eine beliebige Geste: F13 halten, die Maus bewegen, loslassen.")
        #expect(TutorialPresentation.explanation(for: .basicGestures, trigger: key) == key.howTo)
        #expect(TutorialPresentation.accessibilityLabel(for: .anyGesture, trigger: key) == "F13 halten")
        #expect(TutorialPresentation.checklistTitle(for: .anyGesture, trigger: key) == "F13 halten")
        #expect(TutorialPresentation.hint(for: .noGesture, expected: .anyGesture, trigger: key) == key.noStrokeHint)
    }

    @Test func sideButtonTriggerIsNamedWithItsNumber() throws {
        let side = try #require(GestureTrigger(button: .other(3)))
        #expect(TutorialPresentation.symbol(for: .anyGesture, trigger: side) == "Maustaste 4 ziehen")
        #expect(TutorialPresentation.accessibilityLabel(for: .anyGesture, trigger: side) == "Maustaste 4 ziehen")
    }

    @Test func defaultTriggerKeepsTheRightButtonWording() {
        #expect(TutorialPresentation.symbol(for: .anyGesture) == "Rechtsklick ziehen")
        #expect(TutorialPresentation.explanation(for: .basicGestures)
            == "Rechte Maustaste halten, ziehen, loslassen. Auf dem Trackpad: mit zwei Fingern klicken und ziehen.")
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(TutorialPresentation.windowTitle == "Gesto Introduction")
            #expect(TutorialPresentation.progressText(stepNumber: 2, stepCount: 3) == "Step 2 of 3")
            #expect(TutorialPresentation.title(for: .basicGestures) == "Basic Gestures")
            #expect(TutorialPresentation.checklistTitle(for: .direction(.right)) == "Right →")
            #expect(TutorialPresentation.checklistName(for: .direction(.right)) == "Right")
            #expect(TutorialPresentation.instruction(for: .direction(.right)) == "Draw a stroke right: →")
            #expect(TutorialPresentation.settingsTour.count == 3)
            #expect(TutorialPresentation.settingsTour[0].text.hasPrefix("Choose which gesture"))
        }
    }

    @MainActor
    @Test func tutorialNamesBothTriggers() {
        let second = GestureTrigger.controlOptionHold
        #expect(TutorialPresentation.explanation(for: .basicGestures, second: second)
            == GestureTriggers(.secondaryButtonDrag, second: second).howTo)
        #expect(TutorialPresentation.instruction(for: .anyGesture, second: second)
            == "Zeichne eine beliebige Geste mit einem der beiden Auslöser.")
        #expect(TutorialPresentation.hint(for: .noGesture, expected: .anyGesture, second: second)
            == "Kein Strich erkannt. Halte den Auslöser beim Bewegen gedrückt.")
        #expect(TutorialPresentation.instruction(for: .direction(.right), second: second)
            == TutorialPresentation.instruction(for: .direction(.right)))
        Localization.$override.withValue(.english) {
            #expect(TutorialPresentation.instruction(for: .anyGesture, second: second) == "Draw any gesture with either trigger.")
            #expect(TutorialPresentation.hint(for: .noGesture, expected: .anyGesture, second: second)
                == "No stroke recognized. Keep holding the trigger while you move.")
        }
    }
}
