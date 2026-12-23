import GestoCore

/// German texts of the gesture triggers on Linux (issue #282). Modifiers are named Strg, Alt, Umschalt and Super,
/// joined with "+" in that order, so a combination reads "Strg+Alt + Mittelklick ziehen".
public enum LinuxTriggerPresentation {
    public static var customChoiceTitle: String { Localization.text(de: "Eigener Auslöser …", en: "Custom Trigger …") }
    public static var recordingPrompt: String {
        Localization.text(
            de: "Drücke jetzt eine Maustaste, eine Taste oder halte Zusatztasten und lass sie los. Escape bricht ab.",
            en: "Now press a mouse button, press a key, or hold modifier keys and release them. Escape cancels."
        )
    }
    public static var waylandHint: String {
        Localization.text(
            de: "Unter Wayland gelten nur Maustasten ohne Zusatztasten.",
            en: "Under Wayland only mouse buttons without modifier keys work."
        )
    }

    /// Under GNOME Wayland as long as the extension is not active.
    public static var waylandExtensionHint: String {
        Localization.text(
            de: "Tasten und Zusatztasten gehen unter Wayland nur, wenn die GNOME-Erweiterung aktiv ist (Abschnitt „GNOME-Erweiterung“). Bis dahin gelten nur Maustasten ohne Zusatztasten.",
            en: "Under Wayland, keys and modifier keys only work while the GNOME extension is active (section “GNOME Extension”). Until then only mouse buttons without modifier keys work."
        )
    }

    /// For a trigger with Super under GNOME Wayland, where it is not offered.
    public static var waylandSuperNote: String {
        Localization.text(
            de: "Auslöser mit der Super-Taste gibt es unter GNOME-Wayland derzeit nicht: GNOME beansprucht die Taste selbst, Gesto erkennt ihr Loslassen nicht zuverlässig. Es gilt Rechtsklick ziehen.",
            en: "Triggers with the Super key are currently not available under GNOME Wayland: GNOME uses the key itself, and Gesto cannot reliably see its release. Right-click and drag applies instead."
        )
    }

    /// What a trigger with modifiers or a key does differently under Wayland; `nil` for a plain mouse button.
    public static func waylandNote(_ trigger: GestureTrigger) -> String? {
        let drawing = Localization.text(
            de: "Während die Geste gezeichnet wird und bis die Taste losgelassen wird, erreichen andere Tasten und Klicks die App nicht.",
            en: "While the gesture is drawn and until the key is released, other keys and clicks do not reach the app."
        )
        switch trigger.input {
        case .button:
            // The extension holds the keyboard while it waits for the release of the modifiers.
            guard !trigger.modifiers.isEmpty else { return nil }
            return Localization.text(
                de: "Nach der Geste erreichen andere Tasten und Klicks die App erst, wenn die Zusatztaste losgelassen ist.",
                en: "After the gesture, other keys and clicks only reach the app once the modifier key is released."
            )
        case .modifiers:
            return drawing
        case .key:
            return drawing + " " + Localization.text(
                de: "In Apps, die Tastenkürzel selbst abfangen (virtuelle Maschinen, Remote-Desktop), wirkt die Taste nicht.",
                en: "In apps that take over keyboard shortcuts (virtual machines, remote desktop) the key does not work."
            )
        }
    }

    /// The warning for exactly one modifier as the whole trigger under GNOME Wayland: the app never sees its release.
    public static func waylandSingleModifierWarning(_ trigger: GestureTrigger) -> String? {
        guard case .modifiers = trigger.input, trigger.modifiers.rawValue.nonzeroBitCount == 1 else { return nil }
        let name = modifierNames(trigger.modifiers)
        return Localization.text(
            de: "Wer \(name) hält und die Maus bewegt, verliert danach Klick, Mausrad, Ziehen und Kürzel mit dieser Taste, zum Beispiel \(name)+Klick. Besser ist eine Kombination wie Strg+Alt.",
            en: "After holding \(name) and moving the mouse, clicking, the scroll wheel, dragging and shortcuts with that key are lost, for example \(name)+click. A combination such as Ctrl+Alt is better."
        )
    }

    /// Name of the trigger in the dropdown and in the summary.
    public static func displayName(_ trigger: GestureTrigger) -> String {
        let names = modifierNames(trigger.modifiers)
        switch trigger.input {
        case .button(let button):
            let target = buttonTarget(button)
            return names.isEmpty ? Localization.text(de: "\(target) ziehen", en: "\(target) and drag") : Localization.text(de: "\(names) + \(target) ziehen", en: "\(names) + \(target) and drag")
        case .key(let key):
            return names.isEmpty ? Localization.text(de: "\(key.label) halten", en: "Hold \(key.label)") : Localization.text(de: "\(names) + \(key.label) halten", en: "Hold \(names) + \(key.label)")
        case .modifiers:
            return Localization.text(de: "\(names) halten", en: "Hold \(names)")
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
            return Localization.text(de: "\(phrase) halten, die Maus bewegen, loslassen.", en: "Hold \(phrase), move the mouse, release.")
        case .modifiers:
            return Localization.text(de: "\(names) halten, die Maus bewegen, loslassen.", en: "Hold \(names), move the mouse, release.")
        }
    }

    /// Hint above the gesture list: how to draw the gestures with the trigger in use.
    public static func gesturesHint(_ trigger: GestureTrigger) -> String {
        Localization.text(
            de: "Halte den Auslöser („\(displayName(trigger))“) und ziehe in die Richtungen, die die Pfeile zeigen.",
            en: "Hold the trigger (“\(displayName(trigger))”) and drag in the directions the arrows show."
        )
    }

    /// Shown when the user performed the trigger without a stroke.
    public static func noStrokeHint(_ trigger: GestureTrigger) -> String {
        (trigger.isKeyTrigger ? Localization.text(de: "Nicht bewegt. ", en: "Not moved. ") : Localization.text(de: "Nur geklickt. ", en: "Only clicked. ")) + howTo(trigger)
    }

    /// Description under the dropdown.
    public static func detail(_ trigger: GestureTrigger) -> String {
        switch trigger.input {
        case .button:
            Localization.text(
                de: "Ein Klick ohne Strich wird nachgespielt.",
                en: "A click without a stroke is replayed."
            )
        case .key:
            Localization.text(
                de: "Halte die Taste und bewege die Maus. Ohne Bewegung wird der Tastendruck beim Loslassen nachgespielt; ein Klick oder eine andere Taste bricht ab.",
                en: "Hold the key and move the mouse. Without movement the key press is replayed on release; a click or another key cancels."
            )
        case .modifiers:
            Localization.text(
                de: "Halte die Tasten und bewege die Maus. Die Geste gilt beim Loslassen der letzten Taste; ein Klick oder eine andere Taste bricht ab.",
                en: "Hold the keys and move the mouse. The gesture counts when the last key is released; a click or another key cancels."
            )
        }
    }

    /// Summary line of the selected trigger: its name and its description.
    public static func summary(_ trigger: GestureTrigger) -> String {
        "\(displayName(trigger)) – \(detail(trigger))"
    }

    public static func message(_ rejection: TriggerRejection) -> String {
        switch rejection {
        case .plainPrimaryButton:
            Localization.text(
                de: "Linksklick ohne Zusatztaste geht nicht: Jeder normale Klick würde verzögert.",
                en: "A left click without a modifier key is not possible: every normal click would be delayed."
            )
        case .unsupportedKey:
            Localization.text(de: "Diese Taste kann Gesto nicht nachspielen.", en: "Gesto cannot replay this key.")
        }
    }

    /// Warning for Linux. Conflicts that only exist on macOS have no text here.
    public static func message(_ conflict: TriggerConflict) -> String {
        switch conflict {
        case .windowManagerDrag:
            Localization.text(
                de: "Alt oder Super mit Linksklick ziehen verschiebt bei vielen Desktops Fenster. Das geht dann nicht mehr.",
                en: "Dragging with Alt or Super and the left button moves windows on many desktops. That would stop working."
            )
        case .desktopOverviewKey:
            Localization.text(
                de: "Super allein öffnet bei GNOME die Aktivitäten-Übersicht.",
                en: "Super alone opens the Activities overview in GNOME."
            )
        case .selectionModifier:
            Localization.text(
                de: "Mit Umschalt oder Strg wählen viele Apps beim Klicken aus. Ziehen wählt dann nicht mehr aus.",
                en: "With Shift or Ctrl many apps select when you click. Dragging would then no longer select."
            )
        case .typingKey:
            Localization.text(
                de: "Diese Taste brauchst du beim Tippen. Sie wird erst beim Loslassen nachgespielt, Wiederholung beim Halten geht verloren.",
                en: "You need this key for typing. It is only replayed on release, and key repeat while holding is lost."
            )
        case .singleModifier:
            Localization.text(
                de: "Eine einzelne Zusatztaste wird beim Tippen oft gedrückt. Die Geste kann ungewollt starten.",
                en: "A single modifier key is often pressed while typing. The gesture can start unintentionally."
            )
        case .controlClickIsSecondaryClick:
            ""
        }
    }

    /// Modifier names in the order Strg, Alt, Umschalt, Super, joined with "+".
    static func modifierNames(_ modifiers: PointerModifiers) -> String {
        var names: [String] = []
        if modifiers.contains(.control) { names.append(Localization.text(de: "Strg", en: "Ctrl")) }
        if modifiers.contains(.option) { names.append("Alt") }
        if modifiers.contains(.shift) { names.append(Localization.text(de: "Umschalt", en: "Shift")) }
        if modifiers.contains(.command) { names.append("Super") }
        return names.joined(separator: "+")
    }

    private static func buttonTarget(_ button: PointerButton) -> String {
        switch button {
        case .primary: Localization.text(de: "Linksklick", en: "Left-click")
        case .secondary: Localization.text(de: "Rechtsklick", en: "Right-click")
        case .middle: Localization.text(de: "Mittelklick", en: "Middle-click")
        case .other(let number): Localization.text(de: "Maustaste \(number + 1)", en: "Mouse Button \(number + 1)")
        }
    }

    private static func buttonHowTo(_ button: PointerButton, names: String) -> String {
        switch button {
        case .secondary where names.isEmpty:
            Localization.text(
                de: "Rechte Maustaste halten, ziehen, loslassen.",
                en: "Hold the right mouse button, drag, release."
            )
        case .middle where names.isEmpty:
            Localization.text(
                de: "Mitteltaste halten, ziehen, loslassen.",
                en: "Hold the middle mouse button, drag, release."
            )
        case .primary:
            Localization.text(
                de: "\(names) halten, mit der linken Maustaste klicken und ziehen, loslassen.",
                en: "Hold \(names), click and drag with the left mouse button, release."
            )
        case .secondary:
            Localization.text(
                de: "\(names) halten, mit der rechten Maustaste klicken und ziehen, loslassen.",
                en: "Hold \(names), click and drag with the right mouse button, release."
            )
        case .middle:
            Localization.text(
                de: "\(names) halten, mit der Mitteltaste klicken und ziehen, loslassen.",
                en: "Hold \(names), click and drag with the middle mouse button, release."
            )
        case .other(let number) where names.isEmpty:
            Localization.text(
                de: "Maustaste \(number + 1) halten, ziehen, loslassen.",
                en: "Hold mouse button \(number + 1), drag, release."
            )
        case .other(let number):
            Localization.text(
                de: "\(names) halten, Maustaste \(number + 1) drücken und ziehen, loslassen.",
                en: "Hold \(names), press mouse button \(number + 1) and drag, release."
            )
        }
    }
}
