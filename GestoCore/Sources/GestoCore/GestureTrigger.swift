/// User-selectable way to start and end gesture mode (issue #260).
///
/// Raw values are stable identifiers for settings. The button is held and dragged; a modifier
/// trigger also needs exactly one modifier set at the down. Drag and up events match by button
/// only, so a stroke that started with the modifier ends normally even if the modifier was released.
public enum GestureTrigger: String, Sendable, Codable, CaseIterable {
    /// Hold the secondary (right) button and drag. On trackpads: two-finger click and drag.
    case secondaryButtonDrag
    /// Hold the middle button and drag.
    case middleButtonDrag
    /// Hold ⌥ and press the primary (left) button, then drag.
    case optionPrimaryButtonDrag
    /// Hold ⌃ and press the primary (left) button, then drag.
    case controlPrimaryButtonDrag
    /// Hold ⇧ and press the primary (left) button, then drag.
    case shiftPrimaryButtonDrag

    /// Button that is pressed and dragged.
    public var button: PointerButton {
        switch self {
        case .secondaryButtonDrag: .secondary
        case .middleButtonDrag: .middle
        case .optionPrimaryButtonDrag, .controlPrimaryButtonDrag, .shiftPrimaryButtonDrag: .primary
        }
    }

    /// Exact modifier set required at the down. `nil` if the modifiers are ignored.
    public var requiredModifiers: PointerModifiers? {
        switch self {
        case .secondaryButtonDrag, .middleButtonDrag: nil
        case .optionPrimaryButtonDrag: [.option]
        case .controlPrimaryButtonDrag: [.control]
        case .shiftPrimaryButtonDrag: [.shift]
        }
    }

    /// `true` if `event` belongs to this trigger, i.e. it starts, continues or ends a stroke.
    /// Only the down reads the modifiers; drag and up match by button.
    public func matches(_ event: PointerEvent) -> Bool {
        guard event.button == button else { return false }
        guard event.phase == .down, let required = requiredModifiers else { return true }
        return event.modifiers == required
    }
}
