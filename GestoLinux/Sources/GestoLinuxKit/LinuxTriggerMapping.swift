import GestoCore

/// Linux translations of the trigger model (issue #282): evdev button and key codes, X11 modifier masks, GDK
/// buttons from the settings recorder, and what the daemon can do with a trigger. Pure functions, so they are
/// tested without a display.
public enum LinuxTriggerMapping {
    /// evdev code of a mouse button: BTN_LEFT plus the number, for numbers 0 ... 7.
    public static func evdevCode(for button: PointerButton) -> UInt16? {
        guard (0...7).contains(button.number) else { return nil }
        return EventCode.btnLeft + UInt16(button.number)
    }

    /// The button of an evdev code from BTN_LEFT to BTN_TASK; `nil` for every other code.
    public static func button(forEvdevCode code: UInt16) -> PointerButton? {
        guard (EventCode.btnLeft...(EventCode.btnLeft + 7)).contains(code) else { return nil }
        return PointerButton(number: Int(code - EventCode.btnLeft))
    }

    /// The button of a GDK button number (1 left, 2 middle, 3 right, 8 ... 12 side and extra buttons).
    public static func button(forGDKButton number: UInt32) -> PointerButton? {
        switch number {
        case 1: .primary
        case 2: .middle
        case 3: .secondary
        case 8...12: .other(Int(number) - 5)
        default: nil
        }
    }

    /// The evdev key code of an X keycode (evdev + 8). `nil` outside 1...248, the range uinput can replay.
    public static func evdevKeyCode(forXKeycode keycode: UInt32) -> UInt16? {
        let code = Int(keycode) - 8
        guard code >= 1, code <= Int(LinuxKeyCode.virtualKeyboardKeys.upperBound) else { return nil }
        return UInt16(code)
    }

    public static func xKeycode(forEvdev code: UInt16) -> UInt32 {
        UInt32(code) + 8
    }

    /// Modifiers of an X11 state mask: Shift 0x01, Control 0x04, Mod1 (Alt) 0x08, Mod4 (Super) 0x40.
    public static func pointerModifiers(xMask: UInt16) -> PointerModifiers {
        var result: PointerModifiers = []
        if xMask & 0x01 != 0 { result.insert(.shift) }
        if xMask & 0x04 != 0 { result.insert(.control) }
        if xMask & 0x08 != 0 { result.insert(.option) }
        if xMask & 0x40 != 0 { result.insert(.command) }
        return result
    }

    public static func xMask(for modifiers: PointerModifiers) -> UInt16 {
        var mask: UInt16 = 0
        if modifiers.contains(.shift) { mask |= 0x01 }
        if modifiers.contains(.control) { mask |= 0x04 }
        if modifiers.contains(.option) { mask |= 0x08 }
        if modifiers.contains(.command) { mask |= 0x40 }
        return mask
    }

    /// The X11 masks a grab must be placed with: the modifiers with and without Caps Lock (Lock 0x02) and
    /// Num Lock (Mod2 0x10), so lock keys never stop a grab from matching.
    public static func grabModifierVariants(for modifiers: PointerModifiers) -> [UInt32] {
        let base = UInt32(xMask(for: modifiers))
        return [0, 0x02, 0x10, 0x12].map { base | $0 }
    }

    /// Both physical keys of each trigger modifier, as evdev codes.
    public static func modifierKeyCodes(for modifiers: PointerModifiers) -> [UInt16] {
        var codes: [UInt16] = []
        if modifiers.contains(.control) { codes += [LinuxKeyCode.leftCtrl, LinuxKeyCode.rightCtrl] }
        if modifiers.contains(.option) { codes += [LinuxKeyCode.leftAlt, LinuxKeyCode.rightAlt] }
        if modifiers.contains(.shift) { codes += [LinuxKeyCode.leftShift, LinuxKeyCode.rightShift] }
        if modifiers.contains(.command) { codes += [LinuxKeyCode.leftMeta, LinuxKeyCode.rightMeta] }
        return codes
    }

    /// Modifiers of the recorder's bit mask: 1 Shift, 2 Control, 4 Option (Alt), 8 Command (Super).
    public static func pointerModifiers(gestoBits: UInt32) -> PointerModifiers {
        var result: PointerModifiers = []
        if gestoBits & 1 != 0 { result.insert(.shift) }
        if gestoBits & 2 != 0 { result.insert(.control) }
        if gestoBits & 4 != 0 { result.insert(.option) }
        if gestoBits & 8 != 0 { result.insert(.command) }
        return result
    }

    /// Keys that type a character on the US layout (letters, digits, punctuation, Tab, Return, Space, Backspace).
    public static func isTypingKey(_ evdevCode: UInt16) -> Bool {
        switch evdevCode {
        case 2...15, 16...27, 28, 30...41, 43...53, 57: true
        default: false
        }
    }

    /// The recorder input of one GTK event (issue #282). Kind 0 is a button, 1 a key, 2 a modifier change. A key
    /// uinput cannot replay is `nil` inside the input, so the recorder rejects it.
    public static func recorderInput(kind: Int32, code: UInt32, modifiers: UInt32, label: String) -> TriggerRecorder.Input? {
        let pointerModifiers = pointerModifiers(gestoBits: modifiers)
        switch kind {
        case 0:
            guard let button = button(forGDKButton: code) else { return nil }
            return .pointerDown(button, modifiers: pointerModifiers)
        case 1:
            let evdev = evdevKeyCode(forXKeycode: code)
            let key = evdev.flatMap { TriggerKey(code: $0, label: label) }
            return .keyDown(key, modifiers: pointerModifiers, isCancelKey: evdev == EventCode.keyEsc)
        case 2:
            return .modifiersChanged(pointerModifiers)
        default:
            return nil
        }
    }

    /// What the session must provide for a trigger: keys for a key trigger, modified buttons for a button with
    /// modifiers (the modifiers are asked from the desktop), nothing for a plain button.
    private static func requiredCapabilities(for trigger: GestureTrigger) -> TriggerCapabilities {
        if trigger.isKeyTrigger { return .keys }
        return trigger.modifiers.isEmpty ? [] : .modifiedButtons
    }

    /// Whether the session offers the trigger at all. The only place of the rule, and a final one: under GNOME
    /// Wayland Mutter takes the release of Super pressed alone and opens the overview, so a grab of the extension
    /// would wait for the next motion. No trigger with Super is offered there; X11 is not concerned.
    public static func isOffered(_ trigger: GestureTrigger, session: LinuxSession) -> Bool {
        guard session == .gnomeWayland else { return true }
        if trigger.modifiers.contains(.command) { return false }
        guard case .key(let key) = trigger.input else { return true }
        return key.code != LinuxKeyCode.leftMeta && key.code != LinuxKeyCode.rightMeta
    }

    /// The trigger the daemon can run: the chosen one, or the right-button drag if the session does not offer it or
    /// cannot provide what it needs (issue #282).
    public static func effective(
        _ trigger: GestureTrigger, availability: TriggerAvailability, session: LinuxSession = .x11
    ) -> EffectiveTrigger {
        guard isOffered(trigger, session: session) else {
            return EffectiveTrigger(trigger: .secondaryButtonDrag, reportsProblem: true)
        }
        let needed = requiredCapabilities(for: trigger)
        let chosen = EffectiveTrigger(trigger: trigger, reportsProblem: false)
        if needed.isEmpty { return chosen }
        switch availability {
        case .pending:
            return EffectiveTrigger(trigger: .secondaryButtonDrag, reportsProblem: false)
        case .available(let capabilities):
            if capabilities.isSuperset(of: needed) { return chosen }
            return EffectiveTrigger(trigger: .secondaryButtonDrag, reportsProblem: true)
        }
    }
}
