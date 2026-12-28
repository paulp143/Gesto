import GestoCore

/// German texts of the onboarding tutorial (issues #99, #100). Kept out of GestoCore (UI language).
enum TutorialPresentation {
    static var windowTitle: String { Localization.text(de: "Gesto-Einführung", en: "Gesto Introduction") }
    static var continueTitle: String { Localization.text(de: "Weiter", en: "Continue") }
    static var finishTitle: String { Localization.text(de: "Fertig", en: "Done") }
    static var skipTitle: String { Localization.text(de: "Überspringen", en: "Skip") }
    static var windowInactiveText: String {
        Localization.text(
            de: "Klicke in dieses Fenster, um zu üben.",
            en: "Click in this window to practice."
        )
    }
    static var unavailableText: String {
        Localization.text(
            de: "Üben geht nur, während Gesten erkannt werden (Allgemein) und die Berechtigung erteilt ist.",
            en: "Practicing only works while gestures are recognized (General) and the permission is granted."
        )
    }
    static var anywhereNote: String {
        Localization.text(
            de: "Solange dieses Fenster aktiv ist, zählt jede Geste und löst keine Aktion aus.",
            en: "While this window is active, every gesture counts and triggers no action."
        )
    }
    static var stepDoneText: String {
        Localization.text(
            de: "Alle Grundgesten geschafft. Klicke auf „Weiter“.",
            en: "All basic gestures done. Click “Continue”."
        )
    }
    /// Intro of the basic-gestures step: how to perform the trigger the user chose (issue #279). The default is
    /// the right-button drag, the trigger the tutorial taught before triggers became a setting.
    static func basicGesturesIntro(for trigger: GestureTrigger = .secondaryButtonDrag, second: GestureTrigger? = nil) -> String {
        GestureTriggers(trigger, second: second).howTo
    }
    /// Headline of the first step; the later steps use their own title.
    static var welcomeTitle: String { Localization.text(de: "Willkommen bei Gesto", en: "Welcome to Gesto") }
    /// Note below the app-menu grid while no error shows (issue #101).
    static var appMenuLaterNote: String {
        Localization.text(
            de: "Du kannst die Apps jederzeit in den Einstellungen unter „App-Menü“ ändern.",
            en: "You can change the apps at any time in Settings under “App Menu”."
        )
    }

    /// One row of the settings tour (issue #102).
    struct SettingsTourEntry: Equatable {
        let tab: SettingsTab
        let text: String
    }

    /// The tabs the settings step explains, in this order (issue #102).
    static var settingsTour: [SettingsTourEntry] {
        [
            SettingsTourEntry(tab: .gestures, text: Localization.text(
                de: "Lege fest, welche Geste welche Aktion auslöst, schalte Aktionen ab und lege eigene Tastenkürzel an.",
                en: "Choose which gesture triggers which action, turn actions off and create your own keyboard shortcuts."
            )),
            SettingsTourEntry(tab: .appMenu, text: Localization.text(
                de: "Wähle die bis zu acht Apps, die das App-Menü am Mauszeiger anbietet.",
                en: "Choose up to eight apps that the app menu offers at the pointer."
            )),
            SettingsTourEntry(tab: .general, text: Localization.text(
                de: "Pausiere die Gestenerkennung und starte dieses Tutorial erneut.",
                en: "Pause gesture recognition and restart this tutorial."
            )),
        ]
    }
    /// Tab the "Einstellungen öffnen" button opens.
    static let settingsTourTab: SettingsTab = .gestures
    static var openSettingsTitle: String { Localization.text(de: "Einstellungen öffnen", en: "Open Settings") }

    /// "Schritt 1 von 3".
    static func progressText(stepNumber: Int, stepCount: Int) -> String {
        Localization.text(de: "Schritt \(stepNumber) von \(stepCount)", en: "Step \(stepNumber) of \(stepCount)")
    }

    static func title(for step: TutorialStep) -> String {
        switch step {
        case .basicGestures: Localization.text(de: "Grundgesten", en: "Basic Gestures")
        case .appMenu: Localization.text(de: "App-Menü", en: "App Menu")
        case .settings: Localization.text(de: "Einstellungen", en: "Settings")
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

    /// SF Symbol of an exercise without a gesture glyph. Gestures use `HUDGestureSymbol` instead;
    /// `nil` for them and for gestures without a glyph (shown as text then).
    static func systemImage(for exercise: TutorialExercise) -> String? {
        switch exercise {
        case .anyGesture:
            "hand.draw"
        case .direction, .action:
            nil
        }
    }

    /// Intro of the step, shown in the header above the practice area.
    static func explanation(for step: TutorialStep, trigger: GestureTrigger = .secondaryButtonDrag, second: GestureTrigger? = nil) -> String {
        switch step {
        case .basicGestures:
            basicGesturesIntro(for: trigger, second: second)
        case .appMenu:
            Localization.text(
                de: "Mit ↓ öffnest du das App-Menü am Mauszeiger. Klicke auf ein Feld, um eine App hineinzulegen; × leert es.",
                en: "Press ↓ to open the app menu at the pointer. Click a slot to put an app in it; × empties it."
            )
        case .settings:
            Localization.text(
                de: "Öffne die Einstellungen über das Gesto-Symbol in der Menüleiste oder mit der globalen Geste „\(ActionPresentation.title(for: .openGestoSettings))“.",
                en: "Open Settings from the Gesto icon in the menu bar or with the global gesture “\(ActionPresentation.title(for: .openGestoSettings))”."
            )
        }
    }

    /// Large symbol of the exercise: arrows, or "Rechtsklick ziehen" for any gesture.
    static func symbol(for exercise: TutorialExercise, trigger: GestureTrigger = .secondaryButtonDrag) -> String {
        exercise.expectedGesture?.description ?? trigger.displayName
    }

    /// Row title in the checklist, e.g. "Nach rechts →" or "Zurück ←".
    static func checklistTitle(for exercise: TutorialExercise, trigger: GestureTrigger = .secondaryButtonDrag) -> String {
        switch exercise {
        case .anyGesture:
            trigger.displayName
        case .direction(let direction):
            "\(capitalized(GesturePresentation.name(for: direction))) \(Gesture(direction))"
        case .action(let action, let gesture):
            "\(ActionPresentation.title(for: action)) \(gesture)"
        }
    }

    /// Name of a checklist row without its gesture, e.g. "Nach rechts" or "Zurück". The gesture
    /// itself is drawn as a glyph next to it; `checklistTitle` stays the accessibility text.
    static func checklistName(for exercise: TutorialExercise, trigger: GestureTrigger = .secondaryButtonDrag) -> String {
        switch exercise {
        case .anyGesture:
            trigger.displayName
        case .direction(let direction):
            capitalized(GesturePresentation.name(for: direction))
        case .action(let action, _):
            ActionPresentation.title(for: action)
        }
    }

    /// What to do now.
    static func instruction(
        for exercise: TutorialExercise, trigger: GestureTrigger = .secondaryButtonDrag, second: GestureTrigger? = nil
    ) -> String {
        switch exercise {
        case .anyGesture where second != nil:
            // Two lines at most; the header explains both triggers.
            Localization.text(
                de: "Zeichne eine beliebige Geste mit einem der beiden Auslöser.",
                en: "Draw any gesture with either trigger."
            )
        case .anyGesture:
            Localization.text(
                de: "Zeichne eine beliebige Geste: \(trigger.howTo)",
                en: "Draw any gesture: \(trigger.howTo)"
            )
        case .direction(let direction):
            Localization.text(
                de: "Zeichne einen Strich \(GesturePresentation.name(for: direction)): \(Gesture(direction))",
                en: "Draw a stroke \(GesturePresentation.name(for: direction)): \(Gesture(direction))"
            )
        case .action(let action, let gesture):
            Localization.text(
                de: "Zeichne die Geste für „\(ActionPresentation.title(for: action))“: \(gesture)",
                en: "Draw the gesture for “\(ActionPresentation.title(for: action))”: \(gesture)"
            )
        }
    }

    /// VoiceOver text of the exercise symbol.
    static func accessibilityLabel(for exercise: TutorialExercise, trigger: GestureTrigger = .secondaryButtonDrag) -> String {
        guard let gesture = exercise.expectedGesture else { return trigger.displayName }
        return GesturePresentation.accessibilityLabel(for: gesture)
    }

    /// Confirmation for a solved exercise; `nil` otherwise.
    static func confirmation(for attempt: TutorialAttempt) -> String? {
        guard case .accepted(_, let drawn) = attempt else { return nil }
        return Localization.text(de: "Erkannt: \(drawn)", en: "Recognized: \(drawn)")
    }

    /// Hint after a failed attempt; `nil` for success, interruption and ignored captures.
    static func hint(
        for attempt: TutorialAttempt,
        expected: TutorialExercise?,
        trigger: GestureTrigger = .secondaryButtonDrag,
        second: GestureTrigger? = nil
    ) -> String? {
        switch attempt {
        case .wrongGesture(let gesture):
            guard let expected else { return nil }
            return Localization.text(de: "Das war \(gesture). Gesucht: \(symbol(for: expected, trigger: trigger)).", en: "That was \(gesture). Expected: \(symbol(for: expected, trigger: trigger)).")
        case .noGesture where second != nil:
            return Localization.text(
                de: "Kein Strich erkannt. Halte den Auslöser beim Bewegen gedrückt.",
                en: "No stroke recognized. Keep holding the trigger while you move."
            )
        case .noGesture:
            return trigger.noStrokeHint
        case .tooManyDirections:
            return Localization.text(de: "Zu viele Richtungswechsel. Zeichne die Geste in einem ruhigen Zug.", en: "Too many direction changes. Draw the gesture in one smooth stroke.")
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
