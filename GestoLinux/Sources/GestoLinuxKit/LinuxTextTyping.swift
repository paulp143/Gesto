/// Typed text as evdev key strokes (issue #230), for the query that goes into the search field of the Files window.
///
/// evdev codes are physical key positions, so the same character needs another key on another layout. The tables
/// cover the US layout and the German QWERTZ layout (also Austrian) and are written out as `switch` statements,
/// like the shortcut layouts (`LinuxKeyboardLayout`); there is nothing to build at run time. Dead keys (`^`, `´`
/// and the backtick on German) are refused, because the character would only appear together with the next key.
/// A text is typed completely or not at all: one character without a stroke makes the whole text `nil`.
public enum LinuxTextTyping {
    private static let shift = LinuxKeyCode.leftShift
    private static let altGr = LinuxKeyCode.rightAlt

    /// One stroke per character, or `nil` for empty text or a character that has no stroke on `layout`.
    public static func strokes(for text: String, layout: LinuxKeyboardLayout) -> [LinuxKeyStroke]? {
        guard !text.isEmpty else { return nil }
        var strokes: [LinuxKeyStroke] = []
        for character in text {
            guard let stroke = stroke(for: character, layout: layout) else { return nil }
            strokes.append(stroke)
        }
        return strokes
    }

    static func stroke(for character: Character, layout: LinuxKeyboardLayout) -> LinuxKeyStroke? {
        if character == " " { return LinuxKeyStroke(key: LinuxKeyCode.code(for: .space), modifiers: []) }
        if let letter = letterStroke(for: character, layout: layout) { return letter }
        switch layout {
        case .us: return usSymbol(character)
        case .german: return germanSymbol(character)
        }
    }

    /// A to Z and a to z: the key of the lowercase letter, with Shift for a capital.
    private static func letterStroke(for character: Character, layout: LinuxKeyboardLayout) -> LinuxKeyStroke? {
        guard character.isASCII, character.isLetter,
              let code = layout.code(for: Character(character.lowercased())) else { return nil }
        return LinuxKeyStroke(key: code, modifiers: character.isUppercase ? [shift] : [])
    }

    private static func key(_ code: UInt16) -> LinuxKeyStroke { LinuxKeyStroke(key: code, modifiers: []) }
    private static func shifted(_ code: UInt16) -> LinuxKeyStroke { LinuxKeyStroke(key: code, modifiers: [shift]) }
    private static func altGr(_ code: UInt16) -> LinuxKeyStroke { LinuxKeyStroke(key: code, modifiers: [altGr]) }

    /// Digits and punctuation of the US layout.
    private static func usSymbol(_ character: Character) -> LinuxKeyStroke? {
        switch character {
        case "1": key(2)
        case "2": key(3)
        case "3": key(4)
        case "4": key(5)
        case "5": key(6)
        case "6": key(7)
        case "7": key(8)
        case "8": key(9)
        case "9": key(10)
        case "0": key(11)
        case "!": shifted(2)
        case "@": shifted(3)
        case "#": shifted(4)
        case "$": shifted(5)
        case "%": shifted(6)
        case "^": shifted(7)
        case "&": shifted(8)
        case "*": shifted(9)
        case "(": shifted(10)
        case ")": shifted(11)
        case "-": key(12)
        case "_": shifted(12)
        case "=": key(13)
        case "+": shifted(13)
        case "[": key(26)
        case "{": shifted(26)
        case "]": key(27)
        case "}": shifted(27)
        case ";": key(39)
        case ":": shifted(39)
        case "'": key(40)
        case "\"": shifted(40)
        case "`": key(41)
        case "~": shifted(41)
        case "\\": key(43)
        case "|": shifted(43)
        case ",": key(51)
        case "<": shifted(51)
        case ".": key(52)
        case ">": shifted(52)
        case "/": key(53)
        case "?": shifted(53)
        default: nil
        }
    }

    /// Digits, punctuation and umlauts of the German layout. `^`, `´` and the backtick are dead keys and have no entry.
    private static func germanSymbol(_ character: Character) -> LinuxKeyStroke? {
        switch character {
        case "1": key(2)
        case "2": key(3)
        case "3": key(4)
        case "4": key(5)
        case "5": key(6)
        case "6": key(7)
        case "7": key(8)
        case "8": key(9)
        case "9": key(10)
        case "0": key(11)
        case "!": shifted(2)
        case "\"": shifted(3)
        case "§": shifted(4)
        case "$": shifted(5)
        case "%": shifted(6)
        case "&": shifted(7)
        case "/": shifted(8)
        case "(": shifted(9)
        case ")": shifted(10)
        case "=": shifted(11)
        case "ß": key(12)
        case "?": shifted(12)
        case "\\": altGr(12)
        case "{": altGr(8)
        case "[": altGr(9)
        case "]": altGr(10)
        case "}": altGr(11)
        case "@": altGr(16)
        case "€": altGr(18)
        case "ü": key(26)
        case "Ü": shifted(26)
        case "+": key(27)
        case "*": shifted(27)
        case "~": altGr(27)
        case "ö": key(39)
        case "Ö": shifted(39)
        case "ä": key(40)
        case "Ä": shifted(40)
        case "#": key(43)
        case "'": shifted(43)
        case ",": key(51)
        case ";": shifted(51)
        case ".": key(52)
        case ":": shifted(52)
        case "-": key(53)
        case "_": shifted(53)
        case "<": key(LinuxKeyCode.lessGreater)
        case ">": shifted(LinuxKeyCode.lessGreater)
        case "|": altGr(LinuxKeyCode.lessGreater)
        default: nil
        }
    }
}
