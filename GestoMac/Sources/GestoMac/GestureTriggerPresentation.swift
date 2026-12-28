import GestoCore

/// German and English labels of the gesture triggers in the General tab (issue #260). Kept out of GestoCore,
/// which has no user-facing text.
extension GestureTrigger {
    /// The presets of the macOS picker, in its order (issue #375).
    static let macPresets: [GestureTrigger] = presets + [controlOptionHold]

    /// Name of the trigger in the picker.
    var displayName: String {
        switch self {
        case .secondaryButtonDrag: Localization.text(de: "Rechtsklick ziehen", en: "Right-click and drag")
        case .middleButtonDrag: Localization.text(de: "Mittelklick ziehen", en: "Middle-click and drag")
        case .optionPrimaryButtonDrag: Localization.text(de: "⌥ + Linksklick ziehen", en: "⌥ + Left-click and drag")
        case .controlPrimaryButtonDrag: Localization.text(de: "⌃ + Linksklick ziehen", en: "⌃ + Left-click and drag")
        case .shiftPrimaryButtonDrag: Localization.text(de: "⇧ + Linksklick ziehen", en: "⇧ + Left-click and drag")
        default: customDisplayName
        }
    }

    /// One line under the picker, describing how the trigger behaves.
    var detail: String {
        switch self {
        case .secondaryButtonDrag:
            Localization.text(
                de: "Trackpad: Zwei-Finger-Klick und ziehen. Ein Klick ohne Strich öffnet wie gewohnt das Kontextmenü.",
                en: "Trackpad: two-finger click and drag. A click without a stroke opens the context menu as usual."
            )
        case .middleButtonDrag:
            Localization.text(
                de: "Für Mäuse mit Mitteltaste. Ein Klick ohne Strich wird nachgespielt.",
                en: "For mice with a middle button. A click without a stroke is replayed."
            )
        case .optionPrimaryButtonDrag:
            Localization.text(
                de: "Halte ⌥ beim Drücken der linken Maustaste. Ein Klick ohne Strich wird mit ⌥ nachgespielt.",
                en: "Hold ⌥ while pressing the left mouse button. A click without a stroke is replayed with ⌥."
            )
        case .controlPrimaryButtonDrag:
            Localization.text(
                de: "Halte ⌃ beim Drücken der linken Maustaste. Ein Klick ohne Strich wird mit ⌃ nachgespielt.",
                en: "Hold ⌃ while pressing the left mouse button. A click without a stroke is replayed with ⌃."
            )
        case .shiftPrimaryButtonDrag:
            Localization.text(
                de: "Halte ⇧ beim Drücken der linken Maustaste. Ein Klick ohne Strich wird mit ⇧ nachgespielt. Mit ⇧ wählt Finder sonst Bereiche aus.",
                en: "Hold ⇧ while pressing the left mouse button. A click without a stroke is replayed with ⇧. Otherwise ⇧ selects ranges in Finder."
            )
        case .controlOptionHold:
            Localization.text(
                de: "Halte ⌃⌥ und bewege die Maus oder einen Finger auf dem Trackpad. Die Geste gilt, wenn du beide Tasten loslässt; ein Klick oder eine andere Taste bricht ab.",
                en: "Hold ⌃⌥ and move the mouse or one finger on the trackpad. The gesture applies when you release both keys; a click or another key cancels."
            )
        default:
            customDetail
        }
    }
}

extension GestureTrigger {
    /// Title of the picker entry that opens the trigger recorder (issue #279).
    static var customChoiceTitle: String { Localization.text(de: "Eigener Auslöser …", en: "Custom Trigger …") }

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
            let label = symbols.isEmpty ? target : "\(symbols) + \(target)"
            return Localization.text(de: "\(label) ziehen", en: "\(label) and drag")
        case .key(let key):
            let label = symbols.isEmpty ? key.label : "\(symbols) + \(key.label)"
            return Localization.text(de: "\(label) halten", en: "Hold \(label)")
        case .modifiers:
            return Localization.text(de: "\(symbols) halten", en: "Hold \(symbols)")
        }
    }

    /// Description of a trigger that is not one of the five presets.
    fileprivate var customDetail: String {
        switch input {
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
                en: "Hold the keys and move the mouse. The gesture applies when you release the last key; a click or another key cancels."
            )
        }
    }

    /// One line that tells the user how to perform the trigger.
    var howTo: String {
        switch input {
        case .button(let button):
            return Self.buttonHowTo(button, symbols: modifierSymbols)
        case .key(let key):
            let label = modifiers.isEmpty ? key.label : "\(modifierSymbols) + \(key.label)"
            return Localization.text(
                de: "\(label) halten, die Maus bewegen, loslassen.",
                en: "Hold \(label), move the mouse, release."
            )
        case .modifiers:
            let symbols = modifierSymbols
            return Localization.text(
                de: "\(symbols) halten, die Maus bewegen, loslassen.",
                en: "Hold \(symbols), move the mouse, release."
            )
        }
    }

    /// Shown when the user performed the trigger without a stroke.
    var noStrokeHint: String {
        let prefix = isKeyTrigger
            ? Localization.text(de: "Nicht bewegt. ", en: "Did not move. ")
            : Localization.text(de: "Nur geklickt. ", en: "Only clicked. ")
        return prefix + howTo
    }

    private static func buttonTarget(_ button: PointerButton) -> String {
        switch button {
        case .primary: Localization.text(de: "Linksklick", en: "Left-click")
        case .secondary: Localization.text(de: "Rechtsklick", en: "Right-click")
        case .middle: Localization.text(de: "Mittelklick", en: "Middle-click")
        case .other(let number): Localization.text(de: "Maustaste \(number + 1)", en: "Mouse button \(number + 1)")
        }
    }

    private static func buttonHowTo(_ button: PointerButton, symbols: String) -> String {
        switch button {
        case .secondary where symbols.isEmpty:
            Localization.text(
                de: "Rechte Maustaste halten, ziehen, loslassen. Auf dem Trackpad: mit zwei Fingern klicken und ziehen.",
                en: "Hold the right mouse button, drag, release. On the trackpad: click with two fingers and drag."
            )
        case .middle where symbols.isEmpty:
            Localization.text(
                de: "Mitteltaste halten, ziehen, loslassen.",
                en: "Hold the middle button, drag, release."
            )
        case .primary:
            Localization.text(
                de: "\(symbols) halten, mit der linken Maustaste klicken und ziehen, loslassen.",
                en: "Hold \(symbols), click and drag with the left mouse button, release."
            )
        case .secondary:
            Localization.text(
                de: "\(symbols) halten, mit der rechten Maustaste klicken und ziehen, loslassen.",
                en: "Hold \(symbols), click and drag with the right mouse button, release."
            )
        case .middle:
            Localization.text(
                de: "\(symbols) halten, mit der Mitteltaste klicken und ziehen, loslassen.",
                en: "Hold \(symbols), click and drag with the middle button, release."
            )
        case .other(let number) where symbols.isEmpty:
            Localization.text(
                de: "Maustaste \(number + 1) halten, ziehen, loslassen.",
                en: "Hold mouse button \(number + 1), drag, release."
            )
        case .other(let number):
            Localization.text(
                de: "\(symbols) halten, Maustaste \(number + 1) drücken und ziehen, loslassen.",
                en: "Hold \(symbols), press mouse button \(number + 1) and drag, release."
            )
        }
    }
}

extension TriggerRejection {
    /// Shown in the recorder when the press is not accepted.
    var message: String {
        switch self {
        case .plainPrimaryButton:
            Localization.text(
                de: "Linksklick ohne Zusatztaste geht nicht: Jeder normale Klick würde verzögert.",
                en: "A left-click without a modifier key is not possible: every normal click would be delayed."
            )
        case .unsupportedKey:
            Localization.text(
                de: "Diese Taste kann Gesto nicht nachspielen.",
                en: "Gesto cannot replay this key."
            )
        }
    }
}

extension TriggerConflict {
    /// Warning for macOS. Linux-only conflicts have no macOS text (they are never reported on macOS).
    var macMessage: String {
        switch self {
        case .controlClickIsSecondaryClick:
            Localization.text(
                de: "⌃ + Linksklick ist unter macOS ein Rechtsklick. Ohne Strich öffnet sich das Kontextmenü.",
                en: "⌃ + Left-click is a right-click on macOS. Without a stroke the context menu opens."
            )
        case .selectionModifier:
            Localization.text(
                de: "Mit ⇧ oder ⌘ wählen viele Apps beim Klicken aus, ⌘-Klick öffnet Links in neuen Tabs. Ziehen wählt dann nicht mehr aus.",
                en: "With ⇧ or ⌘ many apps select when you click, and ⌘-click opens links in new tabs. Dragging then no longer selects."
            )
        case .typingKey:
            Localization.text(
                de: "Diese Taste brauchst du beim Tippen. Sie wird erst beim Loslassen nachgespielt, Wiederholung beim Halten geht verloren.",
                en: "You need this key for typing. It is replayed only on release, and key repeat while held is lost."
            )
        case .singleModifier:
            Localization.text(
                de: "Eine einzelne Zusatztaste wird beim Tippen oft gedrückt. Die Geste kann ungewollt starten.",
                en: "A single modifier key is often pressed while typing. The gesture can start unintentionally."
            )
        case .windowManagerDrag, .desktopOverviewKey:
            ""
        }
    }
}

extension TriggerOverlap {
    /// Warning below the second trigger (issue #377).
    var macMessage: String {
        switch self {
        case .alreadyCovered:
            Localization.text(
                de: "Die Auslöser überschneiden sich: Einer gilt schon mit jeder Zusatztaste, der andere bringt nichts Zusätzliches.",
                en: "The triggers overlap: one already works with any modifier key, so the other adds nothing."
            )
        case .startsEarly:
            Localization.text(
                de: "Die Auslöser überschneiden sich: Schon beim Halten der Zusatztasten beginnt ein Strich.",
                en: "The triggers overlap: holding the modifier keys already starts a stroke."
            )
        }
    }
}

extension GestureTriggers {
    /// How to perform the trigger, and the second one if it is on (issue #378).
    var howTo: String {
        guard let second else { return first.howTo }
        return Localization.text(
            de: "\(first.howTo) Oder: \(second.howTo)",
            en: "\(first.howTo) Or: \(second.howTo)"
        )
    }
}
