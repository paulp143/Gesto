import GestoCore

/// evdev KEY_* codes for a US layout (linux/input-event-codes.h).
///
/// Codes are physical key positions. The compositor applies the active layout, so shortcuts
/// whose letter sits elsewhere on other layouts (Z on QWERTZ) need a layout mapping later.
/// `LinuxKeyboardLayout` provides that mapping (issue #170); this table is its US part.
public enum LinuxKeyCode {
    public static let leftCtrl: UInt16 = 29
    public static let leftShift: UInt16 = 42
    public static let leftAlt: UInt16 = 56
    public static let leftMeta: UInt16 = 125
    public static let rightCtrl: UInt16 = 97
    public static let rightShift: UInt16 = 54
    public static let rightAlt: UInt16 = 100 // KEY_RIGHTALT, AltGr on German
    public static let rightMeta: UInt16 = 126
    public static let lessGreater: UInt16 = 86 // KEY_102ND

    // Media and brightness keys for system functions (issue #168).
    public static let mute: UInt16 = 113
    public static let volumeDown: UInt16 = 114
    public static let volumeUp: UInt16 = 115
    public static let playPause: UInt16 = 164
    public static let brightnessDown: UInt16 = 224
    public static let brightnessUp: UInt16 = 225

    /// KEY_ESC...KEY_MICMUTE. The virtual keyboard enables all of them, because udev tags a
    /// device as a keyboard only if keys 1–31 are present.
    public static let virtualKeyboardKeys: ClosedRange<UInt16> = 1...248

    /// Code for every character of `KeyCombination.supportedKeys`; `nil` otherwise.
    public static func code(for character: Character) -> UInt16? {
        switch character {
        case "1": 2
        case "2": 3
        case "3": 4
        case "4": 5
        case "5": 6
        case "6": 7
        case "7": 8
        case "8": 9
        case "9": 10
        case "0": 11
        case "-": 12
        case "=": 13
        case "q": 16
        case "w": 17
        case "e": 18
        case "r": 19
        case "t": 20
        case "y": 21
        case "u": 22
        case "i": 23
        case "o": 24
        case "p": 25
        case "[": 26
        case "]": 27
        case "a": 30
        case "s": 31
        case "d": 32
        case "f": 33
        case "g": 34
        case "h": 35
        case "j": 36
        case "k": 37
        case "l": 38
        case ";": 39
        case "'": 40
        case "`": 41
        case "\\": 43
        case "z": 44
        case "x": 45
        case "c": 46
        case "v": 47
        case "b": 48
        case "n": 49
        case "m": 50
        case ",": 51
        case ".": 52
        case "/": 53
        default: nil
        }
    }

    public static func code(for key: SpecialKey) -> UInt16 {
        switch key {
        case .escape: 1
        case .tab: 15
        case .space: 57
        case .home: 102
        case .upArrow: 103
        case .pageUp: 104
        case .leftArrow: 105
        case .rightArrow: 106
        case .end: 107
        case .downArrow: 108
        case .pageDown: 109
        case .backspace: 14
        }
    }
}

/// One shortcut as evdev key presses.
public struct LinuxKeyStroke: Equatable, Sendable {
    /// Modifier codes in the order Ctrl, Shift, Alt, AltGr, without duplicates.
    public let modifiers: [UInt16]
    public let key: UInt16

    /// `.command` and `.control` both become Ctrl, `.option` becomes Alt, `.shift` stays Shift.
    /// Printable keys are placed for `layout`. `nil` if the key has no evdev code.
    public init?(_ combination: KeyCombination, layout: LinuxKeyboardLayout = .us) {
        let code: UInt16?
        switch combination.key {
        case .character(let character): code = layout.code(for: character)
        case .special(let special): code = LinuxKeyCode.code(for: special)
        }
        guard let code else { return nil }
        var modifiers: [UInt16] = []
        if !combination.modifiers.isDisjoint(with: [.command, .control]) { modifiers.append(LinuxKeyCode.leftCtrl) }
        if combination.modifiers.contains(.shift) { modifiers.append(LinuxKeyCode.leftShift) }
        if combination.modifiers.contains(.option) { modifiers.append(LinuxKeyCode.leftAlt) }
        self.modifiers = modifiers
        self.key = code
    }

    /// A key with modifiers as codes, for typed text (#230). Pass them in the order Ctrl, Shift, Alt, AltGr.
    public init(key: UInt16, modifiers: [UInt16]) {
        self.modifiers = modifiers
        self.key = key
    }

    /// A single key without modifiers (media and brightness keys).
    public init(rawKey: UInt16) {
        self.modifiers = []
        self.key = rawKey
    }

    /// Key up for the key and every modifier, then SYN_REPORT. Sent after a failed or partial write so
    /// no Ctrl, Shift or Alt stays pressed on the virtual keyboard.
    public var releaseEvents: [InputEvent] {
        Self.releaseEvents(for: modifiers + [key])
    }

    /// Key up for Ctrl, Shift, Alt, AltGr and Meta, then SYN_REPORT. Sent before the keyboard is destroyed.
    public static var releaseAllModifiersEvents: [InputEvent] {
        releaseEvents(for: [LinuxKeyCode.leftCtrl, LinuxKeyCode.leftShift, LinuxKeyCode.leftAlt, LinuxKeyCode.rightAlt, LinuxKeyCode.leftMeta])
    }

    private static func releaseEvents(for codes: [UInt16]) -> [InputEvent] {
        codes.map { InputEvent(type: EventType.key, code: $0, value: 0) } + [.synReport()]
    }

    /// Modifiers down, SYN, key down, SYN, key up, SYN, modifiers up in reverse order, SYN.
    public var events: [InputEvent] {
        func key(_ code: UInt16, _ value: Int32) -> InputEvent {
            InputEvent(type: EventType.key, code: code, value: value)
        }
        var events: [InputEvent] = []
        for modifier in modifiers { events.append(key(modifier, 1)) }
        if !modifiers.isEmpty { events.append(.synReport()) }
        events.append(key(self.key, 1))
        events.append(.synReport())
        events.append(key(self.key, 0))
        events.append(.synReport())
        if !modifiers.isEmpty {
            for modifier in modifiers.reversed() { events.append(key(modifier, 0)) }
            events.append(.synReport())
        }
        return events
    }
}
