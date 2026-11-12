import CoreGraphics
import Darwin
import GestoCore
import os

/// Stateless translation between Core Graphics events and GestoCore types.
enum CGEventBridge {
    /// Value written to `.eventSourceUserData` of every synthetic mouse and key event Gesto posts ("GESTO").
    /// The tap passes such events through so replays are never captured again.
    static let syntheticEventMarker: Int64 = 0x47_45_53_54_4F

    /// Seconds per `CGEventTimestamp` tick. Event timestamps are mach absolute time units,
    /// which are not nanoseconds on Apple silicon. Computed once.
    static let secondsPerTick: Double = {
        var info = mach_timebase_info_data_t()
        guard mach_timebase_info(&info) == KERN_SUCCESS, info.denom != 0 else { return 1e-9 }
        return Double(info.numer) / Double(info.denom) / 1_000_000_000
    }()

    static let logger = Logger(subsystem: "com.paulp143.gesto", category: "eventTap")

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
