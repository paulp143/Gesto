import Carbon.HIToolbox
import CoreGraphics
import GestoCore
import os

/// Stateless translation between Core Graphics events and GestoCore types.
enum CGEventBridge {
    /// Value written to `.eventSourceUserData` of every synthetic mouse and key event Gesto posts ("GESTO").
    /// The tap passes such events through so replays are never captured again.
    static let syntheticEventMarker: Int64 = 0x47_45_53_54_4F

    /// Seconds per `CGEventTimestamp` tick. `CGEvent.timestamp` is nanoseconds since system
    /// startup. It is not mach absolute time: on Apple silicon (timebase 125/3) converting it
    /// with `mach_timebase_info` inflated every interval by 41.7x, so a 125 Hz mouse showed
    /// 333 ms between points instead of 8 ms.
    static let secondsPerTick: Double = 1e-9

    /// Screen point and time of a platform event, in the units of `pointerEvent` (issue #281).
    static func gesturePoint(location: CGPoint, timestamp: CGEventTimestamp) -> GesturePoint {
        GesturePoint(x: Double(location.x), y: Double(location.y), timestamp: Double(timestamp) * secondsPerTick)
    }

    static let logger = Logger(subsystem: "com.gesto.app", category: "eventTap")

    /// Maps mouse down/dragged/up events of any button to a `PointerEvent`; `nil` for all other
    /// event types. `location` is already in global coordinates, origin top-left, `y` down.
    /// `buttonNumber` (`.mouseEventButtonNumber`, read only for other-button events) tells the middle
    /// button (2) from the rest. `flags` gives the modifiers (issue #260).
    static func pointerEvent(
        type: CGEventType,
        location: CGPoint,
        timestamp: CGEventTimestamp,
        buttonNumber: Int64 = 0,
        flags: CGEventFlags = []
    ) -> PointerEvent? {
        let phase: PointerEvent.Phase
        let button: PointerButton
        switch type {
        case .leftMouseDown:
            phase = .down
            button = .primary
        case .leftMouseDragged:
            phase = .dragged
            button = .primary
        case .leftMouseUp:
            phase = .up
            button = .primary
        case .rightMouseDown:
            phase = .down
            button = .secondary
        case .rightMouseDragged:
            phase = .dragged
            button = .secondary
        case .rightMouseUp:
            phase = .up
            button = .secondary
        case .otherMouseDown:
            phase = .down
            button = otherButton(buttonNumber)
        case .otherMouseDragged:
            phase = .dragged
            button = otherButton(buttonNumber)
        case .otherMouseUp:
            phase = .up
            button = otherButton(buttonNumber)
        default:
            return nil
        }
        let point = GesturePoint(
            x: Double(location.x),
            y: Double(location.y),
            timestamp: Double(timestamp) * secondsPerTick
        )
        return PointerEvent(phase, button: button, at: point, modifiers: pointerModifiers(from: flags))
    }

    /// Button number 2 is the middle button; every other number (side buttons) is `.other(n)`.
    static func otherButton(_ buttonNumber: Int64) -> PointerButton {
        buttonNumber == 2 ? .middle : .other(Int(buttonNumber))
    }

    /// ⇧, ⌃, ⌥ and ⌘ of `flags`. Caps Lock, Fn and the numeric-pad and other bits are ignored, so a
    /// held Caps Lock never changes which trigger matches (issue #260).
    static func pointerModifiers(from flags: CGEventFlags) -> PointerModifiers {
        var modifiers: PointerModifiers = []
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskControl) { modifiers.insert(.control) }
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskCommand) { modifiers.insert(.command) }
        return modifiers
    }

    /// The flags a replayed click carries: the modifiers that started its trigger, so a ⌥-click that
    /// was swallowed while drawing reaches the app as a ⌥-click again (issue #260).
    static func eventFlags(for modifiers: PointerModifiers) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        return flags
    }

    /// Escape (`kVK_Escape`) key-down maps to `true`, key-up to `false`. `nil` for any other key or
    /// event type, and for a key-down while ⌘, ⌥ or ⌃ is held, so system shortcuts such as ⌥⌘⎋
    /// (Force Quit) are never swallowed by the menu. A key-up is always reported, whatever the
    /// modifiers: the user may press ⌘ between Escape down and up, and the tracker must see the
    /// up to release its hold (it passes an up through that it never swallowed).
    static func cancelKeyPhase(type: CGEventType, keyCode: Int64, flags: CGEventFlags) -> Bool? {
        guard keyCode == Int64(kVK_Escape) else { return nil }
        switch type {
        case .keyDown:
            return flags.isDisjoint(with: [.maskCommand, .maskAlternate, .maskControl]) ? true : nil
        case .keyUp:
            return false
        default:
            return nil
        }
    }

    /// Event types of the auxiliary tap that runs only while the menu is engaged: left and other
    /// mouse buttons (down, dragged, up), pointer moves (for the hover highlight) and keys. The right
    /// button is added unless the trigger is the right button, because the main tap reports those only
    /// for the right-button trigger (issue #279).
    static func menuEventMask(for trigger: GestureTrigger) -> CGEventMask {
        var types: [CGEventType] = [
            .leftMouseDown, .leftMouseDragged, .leftMouseUp,
            .otherMouseDown, .otherMouseDragged, .otherMouseUp,
            .mouseMoved,
            .keyDown, .keyUp,
        ]
        if trigger.button != .secondary {
            types += [.rightMouseDown, .rightMouseDragged, .rightMouseUp]
        }
        return mask(types)
    }

    /// Event types of the help bar tap (issue #28): left and other button downs. The right button is added
    /// unless it is the trigger (issue #279). No moves, no keys.
    static func helpBarDismissEventMask(for trigger: GestureTrigger) -> CGEventMask {
        var types: [CGEventType] = [.leftMouseDown, .otherMouseDown]
        if trigger.button != .secondary {
            types.append(.rightMouseDown)
        }
        return mask(types)
    }

    /// Event types of the main tap for `trigger` (issues #260, #279): the trigger button's down, drag and up,
    /// or keys and modifier changes for key and modifier triggers. Everything else never reaches Gesto.
    static func gestureEventMask(for trigger: GestureTrigger) -> CGEventMask {
        switch trigger.input {
        case .button(.primary):
            mask([.leftMouseDown, .leftMouseDragged, .leftMouseUp])
        case .button(.secondary):
            mask([.rightMouseDown, .rightMouseDragged, .rightMouseUp])
        case .button(.middle), .button(.other(_)):
            mask([.otherMouseDown, .otherMouseDragged, .otherMouseUp])
        case .key:
            mask([.keyDown, .keyUp])
        case .modifiers:
            mask([.flagsChanged])
        }
    }

    /// Extra event types of the stroke tap of a key or modifier trigger (issue #281): pointer moves and button
    /// downs while the trigger is held, plus key downs for modifier triggers (they interrupt the stroke).
    /// Zero for button triggers.
    static func strokeEventMask(for trigger: GestureTrigger) -> CGEventMask {
        guard trigger.isKeyTrigger else { return 0 }
        var types: [CGEventType] = [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        if case .modifiers = trigger.input {
            types.append(.keyDown)
        }
        return mask(types)
    }

    // MARK: Two triggers (issue #376)

    /// The main tap reports what either trigger needs.
    static func gestureEventMask(for triggers: GestureTriggers) -> CGEventMask {
        gestureEventMask(for: triggers.first) | (triggers.second.map { gestureEventMask(for: $0) } ?? 0)
    }

    /// The stroke tap reports only what the main tap does not, so every event arrives once.
    static func strokeEventMask(for triggers: GestureTriggers) -> CGEventMask {
        let needed = strokeEventMask(for: triggers.first) | (triggers.second.map { strokeEventMask(for: $0) } ?? 0)
        return needed & ~gestureEventMask(for: triggers)
    }

    /// Without the right button as soon as one trigger is the right button: the main tap reports it then.
    static func menuEventMask(for triggers: GestureTriggers) -> CGEventMask {
        menuEventMask(for: triggers.first) & (triggers.second.map { menuEventMask(for: $0) } ?? .max)
    }

    /// Without the right button as soon as one trigger is the right button, like `menuEventMask(for:)`.
    static func helpBarDismissEventMask(for triggers: GestureTriggers) -> CGEventMask {
        helpBarDismissEventMask(for: triggers.first) & (triggers.second.map { helpBarDismissEventMask(for: $0) } ?? .max)
    }

    /// Maps a key or modifier event to the input of the trigger (issue #281). `keyCode` is clamped to the
    /// 16-bit range, so an out-of-range code never matches a trigger. `nil` for every other event type.
    static func triggerKeyInput(type: CGEventType, keyCode: Int64, flags: CGEventFlags, isRepeat: Bool) -> TriggerKeyInput? {
        let code = UInt16(clamping: keyCode)
        switch type {
        case .keyDown:
            return .keyDown(code: code, modifiers: pointerModifiers(from: flags), isRepeat: isRepeat)
        case .keyUp:
            return .keyUp(code: code)
        case .flagsChanged:
            return .modifiersChanged(pointerModifiers(from: flags))
        default:
            return nil
        }
    }

    private static func mask(_ types: [CGEventType]) -> CGEventMask {
        types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
    }

    /// `true` if Gesto posted this event itself.
    static func isSynthetic(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == syntheticEventMarker
    }

    /// Replays the press that was swallowed while waiting for a gesture (issues #260, #280, #281): a marked
    /// click of the trigger's button at `point` (the original down location) with its button number, or the
    /// trigger key. Modifier triggers replay nothing, because their modifier events were never swallowed.
    /// The trigger's modifiers are part of the replayed event.
    static func postReplay(for trigger: GestureTrigger, at point: GesturePoint) {
        let position = CGPoint(x: point.x, y: point.y)
        let flags = eventFlags(for: trigger.modifiers)
        switch trigger.input {
        case .button(.primary):
            postClick(.leftMouseDown, .leftMouseUp, button: .left, buttonNumber: nil, at: position, flags: flags)
        case .button(.secondary):
            postClick(.rightMouseDown, .rightMouseUp, button: .right, buttonNumber: nil, at: position, flags: flags)
        case .button(.middle):
            postClick(.otherMouseDown, .otherMouseUp, button: .center, buttonNumber: nil, at: position, flags: flags)
        case .button(.other(let number)):
            postClick(.otherMouseDown, .otherMouseUp, button: .center, buttonNumber: Int64(number), at: position, flags: flags)
        case .key(let key):
            postKeystroke(keyCode: CGKeyCode(key.code), flags: flags)
        case .modifiers:
            return
        }
    }

    private static func postClick(
        _ down: CGEventType,
        _ up: CGEventType,
        button: CGMouseButton,
        buttonNumber: Int64?,
        at position: CGPoint,
        flags: CGEventFlags
    ) {
        postSynthetic(down, button: button, buttonNumber: buttonNumber, at: position, flags: flags)
        postSynthetic(up, button: button, buttonNumber: buttonNumber, at: position, flags: flags)
    }

    /// Posts a marked key-down and key-up for `keyCode` carrying exactly `flags`. Creates both
    /// events before posting either, so a key is never left pressed. Posts no separate modifier
    /// events, so the system modifier state is never changed.
    static func postKeystroke(keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false)
        else {
            logger.error("Could not create synthetic key event")
            return
        }
        for event in [down, up] {
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    /// Types `units` (UTF-16) into the focused field: a marked key-down and key-up on virtual key 0,
    /// flags cleared, so held modifiers cannot turn the text into shortcuts (issue #229). Both events
    /// are created before either is posted.
    static func postUnicodeString(_ units: [UniChar]) {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
        else {
            logger.error("Could not create synthetic unicode key event")
            return
        }
        for event in [down, up] {
            event.flags = []
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private static func postSynthetic(
        _ type: CGEventType,
        button: CGMouseButton,
        buttonNumber: Int64?,
        at position: CGPoint,
        flags: CGEventFlags
    ) {
        guard let event = CGEvent(
            mouseEventSource: nil,
            mouseType: type,
            mouseCursorPosition: position,
            mouseButton: button
        ) else {
            logger.error("Could not create synthetic mouse event")
            return
        }
        if let buttonNumber {
            event.setIntegerValueField(.mouseEventButtonNumber, value: buttonNumber)
        } else if button == .center {
            event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        event.post(tap: .cghidEventTap)
    }
}
