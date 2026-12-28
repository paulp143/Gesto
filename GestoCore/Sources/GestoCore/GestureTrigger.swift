/// User-selectable way to start and end gesture mode (issues #260, #279).
///
/// A trigger holds a mouse button, a key, or a set of modifiers. Presets keep their identifiers,
/// which the settings store. A button trigger with modifiers also needs exactly that set at the down.
/// Drag and up events match by button only, so a stroke that started with the modifier ends normally
/// even if the modifier was released.
public struct GestureTrigger: Sendable, Hashable {
    /// What starts the stroke.
    public enum Input: Sendable, Hashable {
        /// Hold this mouse button and drag.
        case button(PointerButton)
        /// Hold this key and move the mouse (issue #281).
        case key(TriggerKey)
        /// Hold exactly this modifier set and move the mouse (issue #281).
        case modifiers
    }

    public let input: Input
    /// Modifier set. For `.button` an empty set means "modifiers ignored"; for `.key` it must match
    /// exactly; for `.modifiers` it is the trigger itself and never empty.
    public let modifiers: PointerModifiers

    /// `nil` for `.primary` without modifiers (a plain left click would delay every click) and for
    /// `.other(n)` outside 3...31.
    public init?(button: PointerButton, modifiers: PointerModifiers = []) {
        if button == .primary, modifiers.isEmpty { return nil }
        if case .other(let number) = button, !(3...31).contains(number) { return nil }
        self.init(uncheckedButton: button, modifiers: modifiers)
    }

    public init(key: TriggerKey, modifiers: PointerModifiers = []) {
        input = .key(key)
        self.modifiers = modifiers
    }

    /// `nil` for an empty set.
    public init?(holding modifiers: PointerModifiers) {
        if modifiers.isEmpty { return nil }
        input = .modifiers
        self.modifiers = modifiers
    }

    private init(uncheckedButton button: PointerButton, modifiers: PointerModifiers) {
        input = .button(button)
        self.modifiers = modifiers
    }

    private init(uncheckedHolding modifiers: PointerModifiers) {
        input = .modifiers
        self.modifiers = modifiers
    }

    public static let secondaryButtonDrag = GestureTrigger(uncheckedButton: .secondary, modifiers: [])
    public static let middleButtonDrag = GestureTrigger(uncheckedButton: .middle, modifiers: [])
    public static let optionPrimaryButtonDrag = GestureTrigger(uncheckedButton: .primary, modifiers: [.option])
    public static let controlPrimaryButtonDrag = GestureTrigger(uncheckedButton: .primary, modifiers: [.control])
    public static let shiftPrimaryButtonDrag = GestureTrigger(uncheckedButton: .primary, modifiers: [.shift])

    /// Hold ⌃⌥ and move the pointer: a preset of the macOS picker (issue #375). Not in `presets`, which the Linux
    /// picker shows by index, and without an identifier, so the settings store it as an object as before.
    public static let controlOptionHold = GestureTrigger(uncheckedHolding: [.control, .option])

    /// The five presets in the order of the picker.
    public static let presets: [GestureTrigger] = [
        secondaryButtonDrag,
        middleButtonDrag,
        optionPrimaryButtonDrag,
        controlPrimaryButtonDrag,
        shiftPrimaryButtonDrag,
    ]

    /// Identifier of each preset, as the settings store it (the former raw values).
    private static let presetIdentifiers: [(identifier: String, trigger: GestureTrigger)] = [
        ("secondaryButtonDrag", secondaryButtonDrag),
        ("middleButtonDrag", middleButtonDrag),
        ("optionPrimaryButtonDrag", optionPrimaryButtonDrag),
        ("controlPrimaryButtonDrag", controlPrimaryButtonDrag),
        ("shiftPrimaryButtonDrag", shiftPrimaryButtonDrag),
    ]

    /// Identifier of a preset; `nil` for every other trigger.
    public var presetIdentifier: String? {
        Self.presetIdentifiers.first { $0.trigger == self }?.identifier
    }

    public init?(presetIdentifier: String) {
        guard let entry = Self.presetIdentifiers.first(where: { $0.identifier == presetIdentifier }) else {
            return nil
        }
        self = entry.trigger
    }

    /// Pressed button; `nil` for key and modifier triggers.
    public var button: PointerButton? {
        if case .button(let button) = input { button } else { nil }
    }

    /// Exact modifier set at the down; `nil` for a button trigger with an empty set (modifiers ignored).
    public var requiredModifiers: PointerModifiers? {
        switch input {
        case .button: modifiers.isEmpty ? nil : modifiers
        case .key, .modifiers: modifiers
        }
    }

    /// `true` for `.key` and `.modifiers`.
    public var isKeyTrigger: Bool {
        if case .button = input { false } else { true }
    }

    /// `false` only for `.modifiers`: modifier events are always forwarded, never replayed.
    public var replaysPress: Bool {
        if case .modifiers = input { false } else { true }
    }

    /// `true` if `event` belongs to this trigger, i.e. it starts, continues or ends a stroke.
    /// Only the down reads the modifiers; drag and up match by button. Key triggers never match.
    public func matches(_ event: PointerEvent) -> Bool {
        guard case .button(let expected) = input, event.button == expected else { return false }
        guard event.phase == .down, let required = requiredModifiers else { return true }
        return event.modifiers == required
    }
}
