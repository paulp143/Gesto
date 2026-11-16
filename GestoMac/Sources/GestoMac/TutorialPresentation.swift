import GestoCore

/// German texts of the onboarding tutorial (issues #99, #100). Kept out of GestoCore (UI language).
enum TutorialPresentation {
    static let windowTitle = "Gesto-Einführung"
    static let continueTitle = "Weiter"
    static let finishTitle = "Fertig"
    static let skipTitle = "Überspringen"
    static let windowInactiveText = "Klicke in dieses Fenster, um zu üben."
    static let unavailableText = "Üben geht nur, während Gesten erkannt werden (Allgemein) und die Berechtigung erteilt ist."
    static let anywhereNote = "Solange dieses Fenster aktiv ist, zählt jede Geste – auch außerhalb des Fensters – und löst keine Aktion aus."
    static let stepDoneText = "Alle Grundgesten geschafft. Klicke auf „Weiter“."
    static let basicGesturesIntro = "Halte die rechte Maustaste gedrückt (Trackpad: mit zwei Fingern klicken), ziehe in eine Richtung und lass los."

    /// "Schritt 1 von 3".
    static func progressText(stepNumber: Int, stepCount: Int) -> String {
        "Schritt \(stepNumber) von \(stepCount)"
    }

    static func title(for step: TutorialStep) -> String {
        switch step {
        case .basicGestures: "Grundgesten"
        case .appMenu: "App-Menü"
        case .settings: "Einstellungen"
        }
    }

    /// Intro of the step. For the app menu and the settings it is the whole page until #101/#102.
    static func explanation(for step: TutorialStep) -> String {
        switch step {
        case .basicGestures:
            basicGesturesIntro
        case .appMenu:
            "Mit ↓ öffnest du das App-Menü an der Mausposition. Klicke ein Symbol, um die App zu starten. Welche Apps im Menü liegen, wählst du in den Einstellungen im Tab „App-Menü“."
        case .settings:
            "Öffne die Einstellungen über das Gesto-Symbol in der Menüleiste oder mit ↑↓. „Gesten“: Geste und Aktion zuordnen. „App-Menü“: Apps wählen. „Allgemein“: Pause, Hilfeleiste, Start bei Anmeldung."
        }
    }

    /// Large symbol of the exercise: arrows, or "Rechtsklick ziehen" for any gesture.
    static func symbol(for exercise: TutorialExercise) -> String {
        exercise.expectedGesture?.description ?? "Rechtsklick ziehen"
    }

    /// Row title in the checklist, e.g. "Nach rechts →" or "Zurück ←".
    static func checklistTitle(for exercise: TutorialExercise) -> String {
        switch exercise {
        case .anyGesture:
            "Rechtsklick ziehen"
        case .direction(let direction):
            "\(capitalized(GesturePresentation.name(for: direction))) \(Gesture(direction))"
        case .action(let action, let gesture):
            "\(ActionPresentation.title(for: action)) \(gesture)"
        }
    }

    /// What to do now.
    static func instruction(for exercise: TutorialExercise) -> String {
        switch exercise {
        case .anyGesture:
            "Zeichne eine beliebige Geste mit der rechten Maustaste."
        case .direction(let direction):
            "Zeichne einen Strich \(GesturePresentation.name(for: direction)): \(Gesture(direction))"
        case .action(let action, let gesture):
            "Zeichne die Geste für „\(ActionPresentation.title(for: action))“: \(gesture)"
        }
    }

    /// VoiceOver text of the exercise symbol.
    static func accessibilityLabel(for exercise: TutorialExercise) -> String {
        guard let gesture = exercise.expectedGesture else { return "Rechtsklick ziehen" }
        return GesturePresentation.accessibilityLabel(for: gesture)
    }

    /// Confirmation for a solved exercise; `nil` otherwise.
    static func confirmation(for attempt: TutorialAttempt) -> String? {
        guard case .accepted(_, let drawn) = attempt else { return nil }
        return "Erkannt: \(drawn)"
    }

    /// Hint after a failed attempt; `nil` for success, interruption and ignored captures.
    static func hint(for attempt: TutorialAttempt, expected: TutorialExercise?) -> String? {
        switch attempt {
        case .wrongGesture(let gesture):
            guard let expected else { return nil }
            return "Das war \(gesture). Gesucht: \(symbol(for: expected))."
        case .noGesture:
            return "Nur geklickt. Rechte Maustaste gedrückt halten, ziehen, dann loslassen."
        case .tooManyDirections:
            return "Zu viele Richtungswechsel. Zeichne die Geste in einem ruhigen Zug."
        case .accepted, .interrupted, .ignored:
            return nil
        }
    }

    static func continueButtonTitle(isLastStep: Bool) -> String {
        isLastStep ? finishTitle : continueTitle
    }

    /// "nach rechts" → "Nach rechts".
    private static func capitalized(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }
}
