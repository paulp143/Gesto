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

/// One key plus modifiers, e.g. ⌃⌥⌘R. Only printable keys of the US ANSI main block are allowed,
/// and command or control is required, so a profile can never type plain text into an app.
public struct KeyCombination: Hashable, Sendable {
    /// Keys a profile may use, as typed without shift on a US layout.
    public static let supportedKeys = "abcdefghijklmnopqrstuvwxyz0123456789-=[]\\;',./`"

    public let key: Character
    public let modifiers: ShortcutModifiers

    /// `nil` unless `key` is in `supportedKeys` and `modifiers` contains `.command` or `.control`.
    public init?(key: Character, modifiers: ShortcutModifiers) {
        guard Self.isSupportedKey(key), !modifiers.isDisjoint(with: [.command, .control]) else { return nil }
        self.key = key
        self.modifiers = modifiers
    }

    public static func isSupportedKey(_ key: Character) -> Bool {
        supportedKeys.contains(key)
    }
}
