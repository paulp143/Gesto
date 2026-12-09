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
    static func pointerEvent(type: CGEventType, location: CGPoint, timestamp: CGEventTimestamp) -> PointerEvent? {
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
            button = .other
        case .otherMouseDragged:
            phase = .dragged
            button = .other
        case .otherMouseUp:
            phase = .up
            button = .other
        default:
            return nil
        }
        let point = GesturePoint(
            x: Double(location.x),
            y: Double(location.y),
            timestamp: Double(timestamp) * secondsPerTick
        )
        return PointerEvent(phase, button: button, at: point)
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

    /// Posts a marked right-button down followed by up at `point`, so the app under the cursor
    /// receives the click that was swallowed while waiting for a gesture.
    static func postReplayClick(at point: GesturePoint) {
        let position = CGPoint(x: point.x, y: point.y)
        postSynthetic(.rightMouseDown, at: position)
        postSynthetic(.rightMouseUp, at: position)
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

    private static func postSynthetic(_ type: CGEventType, at position: CGPoint) {
        guard let event = CGEvent(
            mouseEventSource: nil,
            mouseType: type,
            mouseCursorPosition: position,
            mouseButton: .right
        ) else {
            logger.error("Could not create synthetic mouse event")
            return
        }
        event.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        event.post(tap: .cghidEventTap)
    }
}
