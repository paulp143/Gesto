/// Modifier keys of a profile shortcut. Platform-independent; the platform layer maps them to its flags.
public struct ShortcutModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let command = ShortcutModifiers(rawValue: 1 << 0)
    public static let shift = ShortcutModifiers(rawValue: 1 << 1)
    public static let option = ShortcutModifiers(rawValue: 1 << 2)
    public static let control = ShortcutModifiers(rawValue: 1 << 3)

    /// JSON names in documentation order.
    public static let knownNames: [String] = ["command", "shift", "option", "control"]

    /// JSON names of the contained modifiers, in `knownNames` order.
    public var names: [String] { Self.knownNames.filter { Self.named($0).map(contains) ?? false } }

    /// Modifier for a JSON name; case-sensitive. `nil` for unknown names such as "cmd" or "Command".
    public static func named(_ name: String) -> ShortcutModifiers? {
        switch name {
        case "command": .command
        case "shift": .shift
        case "option": .option
        case "control": .control
        default: nil
        }
    }
}

/// Non-printable keys a shortcut may use (issue #76). Raw values are the stable JSON names in
/// profiles and stored settings. The platform layer maps each to a layout-independent key code.
public enum SpecialKey: String, CaseIterable, Hashable, Sendable {
    case leftArrow
    case rightArrow
    case upArrow
    case downArrow
    case tab
    case space
    case escape
    case pageUp
    case pageDown
    case home
    case end
    /// Backspace (⌫). Deletes text, so like Space and Tab it needs ⌘ or ⌃ (issue #260).
    case backspace

    /// Space, Tab and Backspace type or delete text, or move focus, so like printable keys they need ⌘ or ⌃.
    /// Arrows, Escape, Page Up/Down, Home and End are valid with any modifiers, including none.
    public var requiresCommandOrControl: Bool {
        switch self {
        case .space, .tab, .backspace: true
        default: false
        }
    }
}

/// The key of a shortcut: one printable key of `KeyCombination.supportedKeys` or a special key.
public enum ShortcutKey: Hashable, Sendable {
    case character(Character)
    case special(SpecialKey)

    /// JSON name: the character itself ("r", "[") or the special key's raw value ("leftArrow").
    public var jsonName: String {
        switch self {
        case .character(let character): String(character)
        case .special(let key): key.rawValue
        }
    }

    /// Inverse of `jsonName`. Case-sensitive; `nil` for anything else ("F5", "Return", "R", "").
    public init?(jsonName: String) {
        if jsonName.count == 1, let character = jsonName.first, KeyCombination.isSupportedKey(character) {
            self = .character(character)
        } else if let key = SpecialKey(rawValue: jsonName) {
            self = .special(key)
        } else {
            return nil
        }
    }
}

/// One key plus modifiers, e.g. ⌃⌥⌘R or ⌘←. Printable keys of the US ANSI main block, Space and
/// Tab require command or control, so a profile can never type plain text into an app. Arrows,
/// Escape, Page Up/Down, Home and End need no modifier (issue #76).
public struct KeyCombination: Hashable, Sendable {
    /// Printable keys a profile may use, as typed without shift on a US layout.
    public static let supportedKeys = "abcdefghijklmnopqrstuvwxyz0123456789-=[]\\;',./`"

    public let key: ShortcutKey
    public let modifiers: ShortcutModifiers

    /// Printable key. `nil` unless `key` is in `supportedKeys` and `modifiers` contains `.command` or `.control`.
    public init?(key: Character, modifiers: ShortcutModifiers) {
        guard Self.isSupportedKey(key), !modifiers.isDisjoint(with: [.command, .control]) else { return nil }
        self.key = .character(key)
        self.modifiers = modifiers
    }

    /// Special key. `nil` only for Space or Tab without `.command` or `.control`.
    public init?(special: SpecialKey, modifiers: ShortcutModifiers) {
        if special.requiresCommandOrControl, modifiers.isDisjoint(with: [.command, .control]) { return nil }
        self.key = .special(special)
        self.modifiers = modifiers
    }

    /// Either kind; same rules as the two initializers above.
    public init?(key: ShortcutKey, modifiers: ShortcutModifiers) {
        switch key {
        case .character(let character): self.init(key: character, modifiers: modifiers)
        case .special(let special): self.init(special: special, modifiers: modifiers)
        }
    }

    /// The printable key, `nil` for a special key.
    public var character: Character? {
        if case .character(let character) = key { character } else { nil }
    }

    public static func isSupportedKey(_ key: Character) -> Bool {
        supportedKeys.contains(key)
    }
}
