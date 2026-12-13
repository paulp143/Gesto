import GestoCore

/// German texts of the gesture triggers on Linux (issue #282). Modifiers are named Strg, Alt, Umschalt and Super,
/// joined with "+" in that order, so a combination reads "Strg+Alt + Mittelklick ziehen".
public enum LinuxTriggerPresentation {
    public static let customChoiceTitle = "Eigener Auslöser …"
    public static let recordingPrompt = "Drücke jetzt eine Maustaste, eine Taste oder halte Zusatztasten und lass sie los. Escape bricht ab."
    public static let waylandHint = "Unter Wayland gelten nur Maustasten ohne Zusatztasten."

    /// Name of the trigger in the dropdown and in the summary.
    public static func displayName(_ trigger: GestureTrigger) -> String {
        let names = modifierNames(trigger.modifiers)
        switch trigger.input {
        case .button(let button):
            let target = buttonTarget(button)
            return names.isEmpty ? "\(target) ziehen" : "\(names) + \(target) ziehen"
        case .key(let key):
            return names.isEmpty ? "\(key.label) halten" : "\(names) + \(key.label) halten"
        case .modifiers:
            return "\(names) halten"
        }
    }

    /// One line that tells the user how to perform the trigger.
    public static func howTo(_ trigger: GestureTrigger) -> String {
        let names = modifierNames(trigger.modifiers)
        switch trigger.input {
        case .button(let button):
            return buttonHowTo(button, names: names)
        case .key(let key):
            let phrase = names.isEmpty ? key.label : "\(names) + \(key.label)"
            return "\(phrase) halten, die Maus bewegen, loslassen."
        case .modifiers:
            return "\(names) halten, die Maus bewegen, loslassen."
        }
    }

    /// Hint above the gesture list: how to draw the gestures with the trigger in use.
    public static func gesturesHint(_ trigger: GestureTrigger) -> String {
        "Halte den Auslöser („\(displayName(trigger))“) und ziehe in die Richtungen, die die Pfeile zeigen."
    }

    /// Shown when the user performed the trigger without a stroke.
    public static func noStrokeHint(_ trigger: GestureTrigger) -> String {
        (trigger.isKeyTrigger ? "Nicht bewegt. " : "Nur geklickt. ") + howTo(trigger)
    }

    /// Description under the dropdown.
    public static func detail(_ trigger: GestureTrigger) -> String {
        switch trigger.input {
        case .button:
            "Ein Klick ohne Strich wird nachgespielt."
        case .key:
            "Halte die Taste und bewege die Maus. Ohne Bewegung wird der Tastendruck beim Loslassen nachgespielt; ein Klick oder eine andere Taste bricht ab."
        case .modifiers:
            "Halte die Tasten und bewege die Maus. Die Geste gilt beim Loslassen der letzten Taste; ein Klick oder eine andere Taste bricht ab."
        }
    }

    /// Summary line of the selected trigger: its name and its description.
    public static func summary(_ trigger: GestureTrigger) -> String {
        "\(displayName(trigger)) – \(detail(trigger))"
    }

    public static func message(_ rejection: TriggerRejection) -> String {
        switch rejection {
        case .plainPrimaryButton:
            "Linksklick ohne Zusatztaste geht nicht: Jeder normale Klick würde verzögert."
        case .unsupportedKey:
            "Diese Taste kann Gesto nicht nachspielen."
        }
    }

    /// Warning for Linux. Conflicts that only exist on macOS have no text here.
    public static func message(_ conflict: TriggerConflict) -> String {
        switch conflict {
        case .windowManagerDrag:
            "Alt oder Super mit Linksklick ziehen verschiebt bei vielen Desktops Fenster. Das geht dann nicht mehr."
        case .desktopOverviewKey:
            "Super allein öffnet bei GNOME die Aktivitäten-Übersicht."
        case .selectionModifier:
            "Mit Umschalt oder Strg wählen viele Apps beim Klicken aus. Ziehen wählt dann nicht mehr aus."
        case .typingKey:
            "Diese Taste brauchst du beim Tippen. Sie wird erst beim Loslassen nachgespielt, Wiederholung beim Halten geht verloren."
        case .singleModifier:
            "Eine einzelne Zusatztaste wird beim Tippen oft gedrückt. Die Geste kann ungewollt starten."
        case .controlClickIsSecondaryClick:
            ""
        }
    }

    /// Modifier names in the order Strg, Alt, Umschalt, Super, joined with "+".
    static func modifierNames(_ modifiers: PointerModifiers) -> String {
        var names: [String] = []
        if modifiers.contains(.control) { names.append("Strg") }
        if modifiers.contains(.option) { names.append("Alt") }
        if modifiers.contains(.shift) { names.append("Umschalt") }
        if modifiers.contains(.command) { names.append("Super") }
        return names.joined(separator: "+")
    }

    private static func buttonTarget(_ button: PointerButton) -> String {
        switch button {
        case .primary: "Linksklick"
        case .secondary: "Rechtsklick"
        case .middle: "Mittelklick"
        case .other(let number): "Maustaste \(number + 1)"
        }
    }

    private static func buttonHowTo(_ button: PointerButton, names: String) -> String {
        switch button {
        case .secondary where names.isEmpty:
            "Rechte Maustaste halten, ziehen, loslassen."
        case .middle where names.isEmpty:
            "Mitteltaste halten, ziehen, loslassen."
        case .primary:
            "\(names) halten, mit der linken Maustaste klicken und ziehen, loslassen."
        case .secondary:
            "\(names) halten, mit der rechten Maustaste klicken und ziehen, loslassen."
        case .middle:
            "\(names) halten, mit der Mitteltaste klicken und ziehen, loslassen."
        case .other(let number) where names.isEmpty:
            "Maustaste \(number + 1) halten, ziehen, loslassen."
        case .other(let number):
            "\(names) halten, Maustaste \(number + 1) drücken und ziehen, loslassen."
        }
    }
}
