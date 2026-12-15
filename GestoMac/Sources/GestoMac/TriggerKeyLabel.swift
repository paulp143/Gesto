import Carbon.HIToolbox
import GestoCore

/// Names of keys in the trigger recorder and the settings (issue #281). A label is for display only; the key
/// code is what a trigger matches.
enum TriggerKeyLabel {
    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7",
        kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13",
        kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19",
        kVK_F20: "F20",
    ]

    private static var specialKeys: [Int: String] {
        [
            kVK_Return: "Return", kVK_Tab: "Tab", kVK_Space: Localization.text(de: "Leertaste", en: "Space"),
            kVK_Delete: Localization.text(de: "Löschen", en: "Delete"),
            kVK_Escape: "Esc", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        ]
    }

    /// Keys that type a character on the ANSI layout, plus Return, Tab, Space and Delete. A trigger on one of
    /// them is warned about, because the key is needed for typing.
    private static let typingKeys: Set<Int> = [
        kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H,
        kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P,
        kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X,
        kVK_ANSI_Y, kVK_ANSI_Z,
        kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7,
        kVK_ANSI_8, kVK_ANSI_9,
        kVK_ANSI_Grave, kVK_ANSI_Minus, kVK_ANSI_Equal, kVK_ANSI_LeftBracket, kVK_ANSI_RightBracket,
        kVK_ANSI_Semicolon, kVK_ANSI_Quote, kVK_ANSI_Backslash, kVK_ANSI_Comma, kVK_ANSI_Period, kVK_ANSI_Slash,
        kVK_Return, kVK_Tab, kVK_Space, kVK_Delete,
    ]

    /// Display name: function and special keys by name, other keys by their layout character in upper case,
    /// anything else as `Taste <code>` (`Key <code>` in English). The label is stored with the trigger, so it keeps the language it was recorded in.
    static func label(keyCode: UInt16, character: Character?) -> String {
        let code = Int(keyCode)
        if let name = functionKeys[code] ?? specialKeys[code] {
            return name
        }
        if let character {
            return String(character).uppercased()
        }
        return Localization.text(de: "Taste \(keyCode)", en: "Key \(keyCode)")
    }

    static func isTypingKey(_ code: UInt16) -> Bool {
        typingKeys.contains(Int(code))
    }
}
