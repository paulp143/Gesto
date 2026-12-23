import GestoCore

/// Turns the keys pressed in the gesture dialog into a key combination or a reason why it cannot be used
/// (issue #345). The saved key is the *position* of the pressed key: `LinuxKeyStroke` sends it back to exactly that
/// position, whatever the layout. Only the result is kept, never the keys before it.
public struct ShortcutCapture: Sendable {
    public enum Event: Equatable, Sendable {
        case waiting
        case recorded(RecordedShortcut)
        /// Nothing is recorded; the reason. The capture goes on.
        case rejected(String)
        case cancelled
    }

    /// Gesto's modifier bits of the capture (`gesto_trigger_cb`).
    private enum Bits {
        static let shift: UInt32 = 1
        static let control: UInt32 = 2
        static let alt: UInt32 = 4
        static let superKey: UInt32 = 8
        static let altGr: UInt32 = 16
        static let all: UInt32 = 31
    }

    /// Modifiers and lock keys alone are no combination: Caps Lock 58, Num Lock 69, Scroll Lock 70.
    private static let ignoredCodes: Set<UInt16> = [
        LinuxKeyCode.leftShift, LinuxKeyCode.rightShift, LinuxKeyCode.leftCtrl, LinuxKeyCode.rightCtrl,
        LinuxKeyCode.leftAlt, LinuxKeyCode.rightAlt, LinuxKeyCode.leftMeta, LinuxKeyCode.rightMeta, 58, 69, 70,
    ]

    private let layout: LinuxKeyboardLayout

    public init(layout: LinuxKeyboardLayout) {
        self.layout = layout
    }

    /// `kind` 1 is a key press, `code` its X keycode, `modifiers` Gesto's bits, `label` the GDK name of the key.
    public mutating func handle(kind: Int32, code: UInt32, modifiers: UInt32, label: String) -> Event {
        guard kind == 1 else { return .waiting }
        guard let evdev = LinuxTriggerMapping.evdevKeyCode(forXKeycode: code) else { return .rejected(Self.unsupported) }
        if Self.ignoredCodes.contains(evdev) || label == "ISO_Level3_Shift" { return .waiting }
        if evdev == EventCode.keyEsc, modifiers & Bits.all == 0 { return .cancelled }
        if modifiers & Bits.superKey != 0 {
            return .rejected(Localization.text(de: "Mit der Super-Taste geht es nicht.", en: "The Super key does not work here."))
        }
        if modifiers & Bits.altGr != 0 {
            return .rejected(Localization.text(de: "Mit AltGr geht es nicht.", en: "AltGr does not work here."))
        }
        var held: ShortcutModifiers = []
        if modifiers & Bits.control != 0 { held.insert(.control) }
        if modifiers & Bits.shift != 0 { held.insert(.shift) }
        if modifiers & Bits.alt != 0 { held.insert(.option) }

        let special = SpecialKey.allCases.first { LinuxKeyCode.code(for: $0) == evdev }
        let result: ShortcutRecordingResult
        if let special {
            result = ShortcutRecorder.evaluate(special: special, modifiers: held)
        } else {
            guard let character = layout.character(forKeyCode: evdev) else { return .rejected(Self.unsupported) }
            result = ShortcutRecorder.evaluate(character: character, modifiers: held)
        }
        switch result {
        case .accepted(let keys):
            let title = LinuxFunctionMenu.shortcutLabel(keys, keyName: special == nil ? Self.keyName(label) : nil)
            return .recorded(RecordedShortcut(keys: keys, suggestedTitle: title))
        case .rejected(.missingCommandOrControl):
            return .rejected(Localization.text(de: "Diese Taste braucht Strg.", en: "This key needs Ctrl."))
        case .rejected:
            return .rejected(Self.unsupported)
        }
    }

    private static var unsupported: String {
        Localization.text(de: "Diese Taste geht nicht.", en: "This key does not work here.")
    }

    /// The label of a GDK key name, such as "Ü" for "Udiaeresis"; `nil` to name the character instead.
    private static func keyName(_ label: String) -> String? {
        if label.count == 1 { return label.uppercased() }
        return switch label.lowercased() {
        case "adiaeresis": "Ä"
        case "odiaeresis": "Ö"
        case "udiaeresis": "Ü"
        case "ssharp": "ß"
        case "comma": ","
        case "period": "."
        case "minus": "-"
        case "plus": "+"
        case "numbersign": "#"
        default: nil
        }
    }
}
