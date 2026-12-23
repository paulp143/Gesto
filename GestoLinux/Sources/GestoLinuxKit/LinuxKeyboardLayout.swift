import GestoCore

/// Keyboard layouts Gesto maps shortcuts for (issue #170). Mirrors the macOS decision of issue #43:
/// US and German only, hard-coded tables.
///
/// evdev codes are physical key positions; the compositor applies the active layout. A shortcut names
/// the key by its label ("z"), so on German QWERTZ Ctrl+Z must press the key at the US "y" position.
/// Characters that German QWERTZ only reaches with Shift or AltGr (`= [ ] \ ; ' ` /`) keep their US
/// position, as on macOS.
public enum LinuxKeyboardLayout: String, Sendable, CaseIterable {
    case us
    case german

    /// XKB layout name ("de", "at", "us", "de(nodeadkeys)"). Text from "(" on is ignored, the
    /// rest is trimmed and lowercased. "de" and "at" give `.german`, everything else `.us`.
    public init(xkbLayoutName: String) {
        let base = xkbLayoutName.prefix { $0 != "(" }
        let trimmed = base.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed()
        switch String(trimmed).lowercased() {
        case "de", "at": self = .german
        default: self = .us
        }
    }

    /// evdev code of the key labeled `character` on this layout; `nil` if the character is not in
    /// `KeyCombination.supportedKeys`.
    public func code(for character: Character) -> UInt16? {
        switch self {
        case .us:
            return LinuxKeyCode.code(for: character)
        case .german:
            switch character {
            case "y": return 44 // KEY_Z position
            case "z": return 21 // KEY_Y position
            case "-": return 53 // KEY_SLASH position
            default: return LinuxKeyCode.code(for: character)
            }
        }
    }

    /// The character a shortcut names for the key with `code`, the inverse of `code(for:)`; `nil` if the key types
    /// none of `KeyCombination.supportedKeys`. Where two characters lead to one key, the one of this layout wins: on
    /// German QWERTZ code 53 is "-", not "/".
    public func character(forKeyCode code: UInt16) -> Character? {
        let own: [Character] = switch self {
        case .us: []
        case .german: ["y", "z", "-"]
        }
        return own.first { self.code(for: $0) == code }
            ?? KeyCombination.supportedKeys.first { !own.contains($0) && self.code(for: $0) == code }
    }
}
