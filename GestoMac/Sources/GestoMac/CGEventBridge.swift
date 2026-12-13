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
    /// mouse buttons (down, dragged, up), pointer moves (for the hover highlight) and keys. No
    /// right-button events: the main tap has those.
    static let menuEventMask: CGEventMask = {
        let types: [CGEventType] = [
            .leftMouseDown, .leftMouseDragged, .leftMouseUp,
            .otherMouseDown, .otherMouseDragged, .otherMouseUp,
            .mouseMoved,
            .keyDown, .keyUp,
        ]
        return types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
    }()

    /// Event types of the help bar tap (issue #28): left and other button downs only. No moves, no
    /// keys, no right button (the main tap reports trigger presses through `onTriggerPress`).
    static let helpBarDismissEventMask: CGEventMask = {
        let types: [CGEventType] = [.leftMouseDown, .otherMouseDown]
        return types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
    }()

    /// `true` if Gesto posted this event itself.
    static func isSynthetic(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == syntheticEventMarker
    }

    /// Posts a marked down followed by up of the trigger's button at `point`, so the app under the cursor
    /// receives the click that was swallowed while waiting for a gesture. A modifier trigger replays
    /// its modifiers too (issue #260).
    static func postReplayClick(at point: GesturePoint, trigger: GestureTrigger) {
        let position = CGPoint(x: point.x, y: point.y)
        let flags = eventFlags(for: trigger.requiredModifiers ?? [])
        let kind: (down: CGEventType, up: CGEventType, button: CGMouseButton)
        switch trigger.button {
        case .secondary?:
            kind = (.rightMouseDown, .rightMouseUp, .right)
        case .middle?:
            kind = (.otherMouseDown, .otherMouseUp, .center)
        case .primary?:
            kind = (.leftMouseDown, .leftMouseUp, .left)
        case .other(_)?, nil:
            // Side buttons (Task 8) and key or modifier triggers (Task 9) replay later; until then nothing is posted.
            return
        }
        postSynthetic(kind.down, button: kind.button, at: position, flags: flags)
        postSynthetic(kind.up, button: kind.button, at: position, flags: flags)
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

    private static func postSynthetic(_ type: CGEventType, button: CGMouseButton, at position: CGPoint, flags: CGEventFlags) {
        guard let event = CGEvent(
            mouseEventSource: nil,
            mouseType: type,
            mouseCursorPosition: position,
            mouseButton: button
        ) else {
            logger.error("Could not create synthetic mouse event")
            return
        }
        if button == .center {
            event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        event.post(tap: .cghidEventTap)
    }
}
