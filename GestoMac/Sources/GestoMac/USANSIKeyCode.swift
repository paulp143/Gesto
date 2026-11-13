import Carbon.HIToolbox
import CoreGraphics

/// Virtual key codes of the US ANSI layout for every character of `KeyCombination.supportedKeys`.
/// Used as the fallback when the current keyboard layout cannot type a profile's key.
enum USANSIKeyCode {
    /// Key code for `character`, `nil` for characters outside `KeyCombination.supportedKeys`.
    static func keyCode(for character: Character) -> CGKeyCode? {
        switch character {
        case "a": CGKeyCode(kVK_ANSI_A)
        case "b": CGKeyCode(kVK_ANSI_B)
        case "c": CGKeyCode(kVK_ANSI_C)
        case "d": CGKeyCode(kVK_ANSI_D)
        case "e": CGKeyCode(kVK_ANSI_E)
        case "f": CGKeyCode(kVK_ANSI_F)
        case "g": CGKeyCode(kVK_ANSI_G)
        case "h": CGKeyCode(kVK_ANSI_H)
        case "i": CGKeyCode(kVK_ANSI_I)
        case "j": CGKeyCode(kVK_ANSI_J)
        case "k": CGKeyCode(kVK_ANSI_K)
        case "l": CGKeyCode(kVK_ANSI_L)
        case "m": CGKeyCode(kVK_ANSI_M)
        case "n": CGKeyCode(kVK_ANSI_N)
        case "o": CGKeyCode(kVK_ANSI_O)
        case "p": CGKeyCode(kVK_ANSI_P)
        case "q": CGKeyCode(kVK_ANSI_Q)
        case "r": CGKeyCode(kVK_ANSI_R)
        case "s": CGKeyCode(kVK_ANSI_S)
        case "t": CGKeyCode(kVK_ANSI_T)
        case "u": CGKeyCode(kVK_ANSI_U)
        case "v": CGKeyCode(kVK_ANSI_V)
        case "w": CGKeyCode(kVK_ANSI_W)
        case "x": CGKeyCode(kVK_ANSI_X)
        case "y": CGKeyCode(kVK_ANSI_Y)
        case "z": CGKeyCode(kVK_ANSI_Z)
        case "0": CGKeyCode(kVK_ANSI_0)
        case "1": CGKeyCode(kVK_ANSI_1)
        case "2": CGKeyCode(kVK_ANSI_2)
        case "3": CGKeyCode(kVK_ANSI_3)
        case "4": CGKeyCode(kVK_ANSI_4)
        case "5": CGKeyCode(kVK_ANSI_5)
        case "6": CGKeyCode(kVK_ANSI_6)
        case "7": CGKeyCode(kVK_ANSI_7)
        case "8": CGKeyCode(kVK_ANSI_8)
        case "9": CGKeyCode(kVK_ANSI_9)
        case "-": CGKeyCode(kVK_ANSI_Minus)
        case "=": CGKeyCode(kVK_ANSI_Equal)
        case "[": CGKeyCode(kVK_ANSI_LeftBracket)
        case "]": CGKeyCode(kVK_ANSI_RightBracket)
        case "\\": CGKeyCode(kVK_ANSI_Backslash)
        case ";": CGKeyCode(kVK_ANSI_Semicolon)
        case "'": CGKeyCode(kVK_ANSI_Quote)
        case ",": CGKeyCode(kVK_ANSI_Comma)
        case ".": CGKeyCode(kVK_ANSI_Period)
        case "/": CGKeyCode(kVK_ANSI_Slash)
        case "`": CGKeyCode(kVK_ANSI_Grave)
        default: nil
        }
    }
}
