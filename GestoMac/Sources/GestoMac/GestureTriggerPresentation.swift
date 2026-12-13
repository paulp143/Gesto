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
        default: "Eigener Auslöser" // Names of custom triggers follow in Task 10.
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
            "Eigener Auslöser" // Descriptions of custom triggers follow in Task 10.
        }
    }
}
