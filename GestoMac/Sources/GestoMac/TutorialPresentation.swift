import GestoCore

/// German texts of the onboarding tutorial (issues #99, #100). Kept out of GestoCore (UI language).
enum TutorialPresentation {
    static let windowTitle = "Gesto-Einführung"
    static let continueTitle = "Weiter"
    static let finishTitle = "Fertig"
    static let skipTitle = "Überspringen"
    static let windowInactiveText = "Klicke in dieses Fenster, um zu üben."
    static let unavailableText = "Üben geht nur, während Gesten erkannt werden (Allgemein) und die Berechtigung erteilt ist."
    static let anywhereNote = "Solange dieses Fenster aktiv ist, zählt jede Geste und löst keine Aktion aus."
    static let stepDoneText = "Alle Grundgesten geschafft. Klicke auf „Weiter“."
    static let basicGesturesIntro = "Rechte Maustaste halten, ziehen, loslassen. Auf dem Trackpad: mit zwei Fingern klicken und ziehen."
    /// Headline of the first step; the later steps use their own title.
    static let welcomeTitle = "Willkommen bei Gesto"
    /// Note below the app-menu grid while no error shows (issue #101).
    static let appMenuLaterNote = "Du kannst die Apps jederzeit in den Einstellungen im Tab „App-Menü“ ändern."

    /// One row of the settings tour (issue #102).
    struct SettingsTourEntry: Equatable {
        let tab: SettingsTab
        let text: String
    }

    /// The tabs the settings step explains, in this order (issue #102).
    static let settingsTour: [SettingsTourEntry] = [
        SettingsTourEntry(tab: .gestures, text: "Lege fest, welche Geste welche Aktion auslöst, schalte Aktionen ab und lege eigene Tastenkürzel an."),
        SettingsTourEntry(tab: .appMenu, text: "Wähle die bis zu acht Apps, die das App-Menü am Mauszeiger anbietet."),
        SettingsTourEntry(tab: .general, text: "Pausiere die Gestenerkennung, stelle die Hilfeleiste ein und starte dieses Tutorial erneut."),
    ]
    /// Tab the "Einstellungen öffnen" button opens.
    static let settingsTourTab: SettingsTab = .gestures
    static let openSettingsTitle = "Einstellungen öffnen"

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

    /// Headline of the window: a welcome on the first step, the step title afterwards.
    static func headerTitle(for step: TutorialStep) -> String {
        step == .basicGestures ? welcomeTitle : title(for: step)
    }

    /// SF Symbol of a step: the pointer in the centre of the app-menu grid, the gear of the
    /// settings step.
    static func systemImage(for step: TutorialStep) -> String {
        switch step {
        case .basicGestures: "hand.draw"
        case .appMenu: "cursorarrow"
        case .settings: "gearshape"
        }
    }

    /// SF Symbol of an exercise; `nil` when the gesture has no single arrow (shown as text then).
    static func systemImage(for exercise: TutorialExercise) -> String? {
        switch exercise {
        case .anyGesture:
            "hand.draw"
        case .direction(let direction):
            switch direction {
            case .up: "arrow.up"
            case .down: "arrow.down"
            case .left: "arrow.left"
            case .right: "arrow.right"
            }
        case .action:
            nil
        }
    }

    /// Intro of the step, shown in the header above the practice area.
    static func explanation(for step: TutorialStep) -> String {
        switch step {
        case .basicGestures:
            basicGesturesIntro
        case .appMenu:
            "Mit ↓ öffnest du das App-Menü am Mauszeiger. Klicke auf ein Feld, um eine App hineinzulegen; × leert es."
        case .settings:
            "Öffne die Einstellungen über das Gesto-Symbol in der Menüleiste oder mit der globalen Geste „\(ActionPresentation.title(for: .openGestoSettings))“."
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
