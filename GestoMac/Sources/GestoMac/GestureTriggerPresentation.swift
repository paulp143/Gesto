import GestoCore

/// German labels of the gesture triggers in the General tab (issue #260). Kept out of GestoCore,
/// which has no user-facing text.
extension GestureTrigger {
    /// Name of the trigger in the picker.
    var displayName: String {
        switch self {
        case .secondaryButtonDrag: "Rechtsklick ziehen"
        case .middleButtonDrag: "Mittelklick ziehen"
        case .optionPrimaryButtonDrag: "⌥ + Linksklick ziehen"
        case .controlPrimaryButtonDrag: "⌃ + Linksklick ziehen"
        case .shiftPrimaryButtonDrag: "⇧ + Linksklick ziehen"
        default: customDisplayName
        }
    }

    /// One line under the picker, describing how the trigger behaves.
    var detail: String {
        switch self {
        case .secondaryButtonDrag:
            "Trackpad: Zwei-Finger-Klick und ziehen. Ein Klick ohne Strich öffnet wie gewohnt das Kontextmenü."
        case .middleButtonDrag:
            "Für Mäuse mit Mitteltaste. Ein Klick ohne Strich wird nachgespielt."
        case .optionPrimaryButtonDrag:
            "Halte ⌥ beim Drücken der linken Maustaste. Ein Klick ohne Strich wird mit ⌥ nachgespielt."
        case .controlPrimaryButtonDrag:
            "Halte ⌃ beim Drücken der linken Maustaste. Ein Klick ohne Strich wird mit ⌃ nachgespielt."
        case .shiftPrimaryButtonDrag:
            "Halte ⇧ beim Drücken der linken Maustaste. Ein Klick ohne Strich wird mit ⇧ nachgespielt. Mit ⇧ wählt Finder sonst Bereiche aus."
        default:
            customDetail
        }
    }
}

extension GestureTrigger {
    /// Title of the picker entry that opens the trigger recorder (issue #279).
    static let customChoiceTitle = "Eigener Auslöser …"

    /// The modifier symbols in the order ⌃⌥⇧⌘, without separator.
    var modifierSymbols: String {
        var symbols = ""
        if modifiers.contains(.control) { symbols += "⌃" }
        if modifiers.contains(.option) { symbols += "⌥" }
        if modifiers.contains(.shift) { symbols += "⇧" }
        if modifiers.contains(.command) { symbols += "⌘" }
        return symbols
    }

    /// Name of a trigger that is not one of the five presets (issue #280, #281).
    fileprivate var customDisplayName: String {
        let symbols = modifierSymbols
        switch input {
        case .button(let button):
            let target = Self.buttonTarget(button)
            return symbols.isEmpty ? "\(target) ziehen" : "\(symbols) + \(target) ziehen"
        case .key(let key):
            return symbols.isEmpty ? "\(key.label) halten" : "\(symbols) + \(key.label) halten"
        case .modifiers:
            return "\(symbols) halten"
        }
    }

    /// Description of a trigger that is not one of the five presets.
    fileprivate var customDetail: String {
        switch input {
        case .button:
            "Ein Klick ohne Strich wird nachgespielt."
        case .key:
            "Halte die Taste und bewege die Maus. Ohne Bewegung wird der Tastendruck beim Loslassen nachgespielt; ein Klick oder eine andere Taste bricht ab."
        case .modifiers:
            "Halte die Tasten und bewege die Maus. Die Geste gilt beim Loslassen der letzten Taste; ein Klick oder eine andere Taste bricht ab."
        }
    }

    /// One line that tells the user how to perform the trigger.
    var howTo: String {
        switch input {
        case .button(let button):
            Self.buttonHowTo(button, symbols: modifierSymbols)
        case .key(let key):
            "\(modifiers.isEmpty ? key.label : "\(modifierSymbols) + \(key.label)") halten, die Maus bewegen, loslassen."
        case .modifiers:
            "\(modifierSymbols) halten, die Maus bewegen, loslassen."
        }
    }

    /// Shown when the user performed the trigger without a stroke.
    var noStrokeHint: String {
        (isKeyTrigger ? "Nicht bewegt. " : "Nur geklickt. ") + howTo
    }

    private static func buttonTarget(_ button: PointerButton) -> String {
        switch button {
        case .primary: "Linksklick"
        case .secondary: "Rechtsklick"
        case .middle: "Mittelklick"
        case .other(let number): "Maustaste \(number + 1)"
        }
    }

    private static func buttonHowTo(_ button: PointerButton, symbols: String) -> String {
        switch button {
        case .secondary where symbols.isEmpty:
            "Rechte Maustaste halten, ziehen, loslassen. Auf dem Trackpad: mit zwei Fingern klicken und ziehen."
        case .middle where symbols.isEmpty:
            "Mitteltaste halten, ziehen, loslassen."
        case .primary:
            "\(symbols) halten, mit der linken Maustaste klicken und ziehen, loslassen."
        case .secondary:
            "\(symbols) halten, mit der rechten Maustaste klicken und ziehen, loslassen."
        case .middle:
            "\(symbols) halten, mit der Mitteltaste klicken und ziehen, loslassen."
        case .other(let number) where symbols.isEmpty:
            "Maustaste \(number + 1) halten, ziehen, loslassen."
        case .other(let number):
            "\(symbols) halten, Maustaste \(number + 1) drücken und ziehen, loslassen."
        }
    }
}

extension TriggerRejection {
    /// Shown in the recorder when the press is not accepted.
    var message: String {
        switch self {
        case .plainPrimaryButton:
            "Linksklick ohne Zusatztaste geht nicht: Jeder normale Klick würde verzögert."
        case .unsupportedKey:
            "Diese Taste kann Gesto nicht nachspielen."
        }
    }
}

extension TriggerConflict {
    /// Warning for macOS. Linux-only conflicts have no macOS text (they are never reported on macOS).
    var macMessage: String {
        switch self {
        case .controlClickIsSecondaryClick:
            "⌃ + Linksklick ist unter macOS ein Rechtsklick. Ohne Strich öffnet sich das Kontextmenü."
        case .selectionModifier:
            "Mit ⇧ oder ⌘ wählen viele Apps beim Klicken aus, ⌘-Klick öffnet Links in neuen Tabs. Ziehen wählt dann nicht mehr aus."
        case .typingKey:
            "Diese Taste brauchst du beim Tippen. Sie wird erst beim Loslassen nachgespielt, Wiederholung beim Halten geht verloren."
        case .singleModifier:
            "Eine einzelne Zusatztaste wird beim Tippen oft gedrückt. Die Geste kann ungewollt starten."
        case .windowManagerDrag, .desktopOverviewKey:
            ""
        }
    }
}
