import Foundation

/// Why a pressed combination cannot become a user shortcut (issue #75).
public enum ShortcutRejection: Hashable, Sendable {
    /// No printable key, or a key outside `KeyCombination.supportedKeys` (keypad, F-keys, Return,
    /// Delete, umlauts). Special keys of issue #76 arrive through `evaluate(special:modifiers:)`.
    case unsupportedKey
    /// Neither ⌘ nor ⌃ is held.
    case missingCommandOrControl
    /// The combination belongs to macOS (see `SystemShortcuts`).
    case reservedBySystem(KeyCombination)
}

/// Outcome of one key press while recording.
public enum ShortcutRecordingResult: Hashable, Sendable {
    /// The key press formed a valid user shortcut.
    case accepted(KeyCombination)
    /// The key press was rejected.
    case rejected(ShortcutRejection)
}

/// Turns one key press into a `KeyCombination`. Pure; the platform layer resolves `character`
/// through the keyboard layout.
public enum ShortcutRecorder {
    /// Checks in this order, so one press gives exactly one hint:
    /// 1. `character` lowercased is a single supported key, else `.unsupportedKey`
    /// 2. `modifiers` contains ⌘ or ⌃, else `.missingCommandOrControl`
    /// 3. not reserved by `SystemShortcuts`, else `.reservedBySystem`
    public static func evaluate(character: Character?, modifiers: ShortcutModifiers) -> ShortcutRecordingResult {
        guard let character else {
            return .rejected(.unsupportedKey)
        }
        let lowered = String(character).lowercased()
        guard lowered.count == 1, let key = lowered.first, KeyCombination.isSupportedKey(key) else {
            return .rejected(.unsupportedKey)
        }
        guard let keys = KeyCombination(key: key, modifiers: modifiers) else {
            return .rejected(.missingCommandOrControl)
        }
        if SystemShortcuts.isReserved(keys) {
            return .rejected(.reservedBySystem(keys))
        }
        return .accepted(keys)
    }

    /// A special key (issue #76). Checks in this order:
    /// 1. Space and Tab need ⌘ or ⌃, else `.missingCommandOrControl`
    /// 2. not reserved by `SystemShortcuts`, else `.reservedBySystem`
    public static func evaluate(special: SpecialKey, modifiers: ShortcutModifiers) -> ShortcutRecordingResult {
        guard let keys = KeyCombination(special: special, modifiers: modifiers) else {
            return .rejected(.missingCommandOrControl)
        }
        if SystemShortcuts.isReserved(keys) {
            return .rejected(.reservedBySystem(keys))
        }
        return .accepted(keys)
    }
}

/// macOS system shortcuts the recorder refuses. Only combinations `KeyCombination` can express.
/// ⌘Tab and ⌘Space are allowed (issue #76).
public enum SystemShortcuts {
    /// Exact matches (key and full modifier set).
    public static let reserved: Set<KeyCombination> = [
        combo("q", [.command]),
        combo("q", [.command, .shift]),
        combo("q", [.command, .option, .shift]),
        combo("q", [.command, .control]),
        combo("3", [.command, .shift]),
        combo("4", [.command, .shift]),
        combo("5", [.command, .shift]),
        combo("3", [.command, .control, .shift]),
        combo("4", [.command, .control, .shift]),
        combo("d", [.command, .option]),
    ]

    private static func combo(_ key: Character, _ modifiers: ShortcutModifiers) -> KeyCombination {
        KeyCombination(key: key, modifiers: modifiers)!
    }

    /// Returns `true` if `keys` is a reserved macOS system shortcut.
    public static func isReserved(_ keys: KeyCombination) -> Bool {
        reserved.contains(keys)
    }
}
