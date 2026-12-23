import GestoCore

/// How a stroke ended: with a recognized gesture, or as a click, overflow or cancel without one.
public enum StrokeEnd: Sendable, Equatable {
    case gesture(Gesture)
    case withoutGesture
    /// A key stroke ended as a plain press: the trigger key is replayed through the virtual keyboard (issue #282).
    case replayTriggerKey
}

/// Feeds the evdev frames of one mouse into GestoCore's `StrokeTracker` and produces the events
/// for the virtual twin device.
///
/// Motion, wheels and all other buttons are always forwarded, so the cursor keeps moving while a
/// gesture is drawn (as on macOS). Only the right button is held back while the tracker swallows
/// it; a plain click is replayed when the button is released. evdev reports raw counts, so
/// coordinates here are relative to the stroke's down point, not screen points.
public struct GestureFrameEngine: Sendable {
    /// Plain right click replayed after a stroke that never left the click radius. All events carry
    /// the time of the frame that triggered the replay, so latency measurements against the kernel
    /// timestamps stay valid (a timestamp of 0 would look like hours of delay).
    public static func replayFrames(button code: UInt16 = EventCode.btnRight, seconds: Int = 0, microseconds: Int = 0) -> [InputEvent] {
        [
            InputEvent(type: EventType.key, code: code, value: 1, seconds: seconds, microseconds: microseconds),
            .synReport(seconds: seconds, microseconds: microseconds),
            InputEvent(type: EventType.key, code: code, value: 0, seconds: seconds, microseconds: microseconds),
            .synReport(seconds: seconds, microseconds: microseconds),
        ]
    }

    private var tracker: StrokeTracker
    /// The trigger that starts the stroke (issue #282). Its button is the one swallowed and replayed.
    private var trigger: GestureTrigger
    /// evdev code of the trigger's button; `nil` for key and modifier triggers, whose button the engine never sees.
    private var triggerCode: UInt16?
    /// Position relative to the down point, in raw counts. Reset on every right down.
    private var x: Double = 0
    private var y: Double = 0
    private var isTriggerHeld = false
    /// `true` from a swallowed right down until its up: BTN_RIGHT events must not reach the twin.
    private var dropsTriggerButton = false
    /// Key and button codes the twin currently holds down. Lets `resynchronize` release them after
    /// SYN_DROPPED: a lost release would otherwise leave the compositor dragging forever.
    private var pressedKeys: [UInt16] = []
    /// Last progress of the current frame for the HUD; read and cleared by `takeProgress()`.
    private var progress: StrokeProgress?
    /// Directions of the current stroke, in order. Capacity reserved once, reset on every right down.
    private var directions: [Direction] = []
    /// Spaces the trail ticks (issue #177). Fed with the kernel timestamps of the frames, so it needs no timer.
    private var trailThrottle = TrailTickThrottle()
    /// `true` once a coalesced trail tick is due; read and cleared by `takeTrailTick()`.
    private var trailTick = false
    /// `true` after a swallowed right press; read and cleared by `takePressed()`. Kept apart from `progress`:
    /// motion in the same frame can leave the click radius and overwrite `.pressed` there.
    private var pressed = false
    /// `true` after a press of the trigger button that passed through because the page was blocked; read and cleared
    /// by `takeBlockedPress()` (issue #336).
    private var blockedPress = false

    public init(tracker: StrokeTracker = StrokeTracker()) {
        self.tracker = tracker
        self.trigger = tracker.trigger
        self.triggerCode = tracker.trigger.button.flatMap(LinuxTriggerMapping.evdevCode(for:))
        pressedKeys.reserveCapacity(8)
        directions.reserveCapacity(RecognizerConfiguration.defaultMaximumDirections)
    }

    /// The last progress since the previous call, or `nil`. Allocates only when a direction was added.
    public mutating func takeProgress() -> StrokeProgress? {
        defer { progress = nil }
        return progress
    }

    /// `true` once after a swallowed right press, even if motion in the same frame already replaced the
    /// `.pressed` progress with `.visible` or `.directions` (issue #177). The HUD and the trail need the press.
    public mutating func takePressed() -> Bool {
        defer { pressed = false }
        return pressed
    }

    /// `true` once after a press that was let through on a blocked page: of the trigger button, or, with a key or
    /// modifier trigger, of any mouse button. The page may be another one by now, which the daemon finds out by
    /// asking the agent again.
    public mutating func takeBlockedPress() -> Bool {
        defer { blockedPress = false }
        return blockedPress
    }

    /// `true` once for every coalesced trail tick since the previous call (issue #177): the stroke is visible
    /// and at least 16 ms of kernel time passed since the last tick. Costs a flag read.
    public mutating func takeTrailTick() -> Bool {
        defer { trailTick = false }
        return trailTick
    }

    /// Changes the trigger (issue #282). An active stroke is cancelled, because its button may be gone.
    public mutating func setTrigger(_ trigger: GestureTrigger) {
        self.trigger = trigger
        triggerCode = trigger.button.flatMap(LinuxTriggerMapping.evdevCode(for:))
        tracker = StrokeTracker(trigger: trigger, configuration: tracker.configuration)
        isTriggerHeld = false
        dropsTriggerButton = false
    }

    /// Changes the tolerance for the next stroke (issue #177); an active stroke keeps its click radius.
    public mutating func setConfiguration(_ configuration: RecognizerConfiguration) {
        tracker.setConfiguration(configuration)
    }

    public var isStrokeActive: Bool { tracker.isStrokeActive }

    /// `frame` ends with SYN_REPORT. Appends forwarded and replayed events to `output`; never clears it. `isBlocked`:
    /// a press of the trigger button in this frame passes through and starts no stroke (the page in front is blocked).
    public mutating func process(
        _ frame: [InputEvent],
        into output: inout [InputEvent],
        readModifiers: () -> PointerModifiers? = { [] },
        isBlocked: Bool = false
    ) -> StrokeEnd? {
        guard let last = frame.last else { return nil }
        let timestamp = last.timestamp
        var pendingX = 0.0
        var pendingY = 0.0
        var dropRightInFrame = false
        var replay = false
        var end: StrokeEnd?

        // Pass 1: decide what the tracker does with this frame.
        for event in frame {
            switch (event.type, event.code) {
            case (EventType.rel, EventCode.relX):
                pendingX += Double(event.value)
            case (EventType.rel, EventCode.relY):
                pendingY += Double(event.value)
            case (EventType.key, let code)
                where triggerCode == nil && isBlocked && event.value == 1
                    && code >= EventCode.btnLeft && code <= EventCode.btnTask:
                // A key or modifier trigger: its press never comes through here, but a press of any mouse button on a
                // blocked page is the user at work on the page. Reported once per press (a flag, no work per motion).
                blockedPress = true
            case (EventType.key, let code) where code == triggerCode:
                flush(&pendingX, &pendingY, timestamp)
                switch event.value {
                case 1:
                    // The page in front is blocked (issue #336): the press passes through, whatever the trigger is.
                    // Looked at only here, so a stroke that is running goes on.
                    if isBlocked {
                        blockedPress = true
                        break
                    }
                    // The modifiers are read only here, at the press; `nil` lets the press pass through.
                    guard let modifiers = pressModifiers(readModifiers) else { break }
                    // Motion earlier in the frame happened before the press and is no part of the stroke.
                    pendingX = 0
                    pendingY = 0
                    x = 0
                    y = 0
                    isTriggerHeld = true
                    if case .suppress = tracker.handle(pointer(.down, x, y, timestamp, modifiers: modifiers)) {
                        dropsTriggerButton = true
                        dropRightInFrame = true
                        directions.removeAll(keepingCapacity: true)
                        trailThrottle.reset()
                        progress = .pressed
                        pressed = true
                    }
                case 0:
                    isTriggerHeld = false
                    switch tracker.handle(pointer(.up, x, y, timestamp)) {
                    case .replayClick:
                        replay = true
                        end = .withoutGesture
                    case .deliver(let gesture):
                        end = .gesture(gesture)
                    case .suppress:
                        end = .withoutGesture
                    case .passThrough:
                        break
                    }
                    if dropsTriggerButton {
                        dropRightInFrame = true
                        dropsTriggerButton = false
                    }
                default:
                    // Autorepeat (value 2) never reaches the tracker.
                    if dropsTriggerButton { dropRightInFrame = true }
                }
            default:
                break
            }
        }
        flush(&pendingX, &pendingY, timestamp)

        // Pass 2: copy everything except the held-back trigger button and its scan code.
        let endsWithSync = last.type == EventType.syn && last.code == EventCode.synReport
        var copied = 0
        for event in frame {
            if event.type == EventType.syn, event.code == EventCode.synReport { continue }
            if dropRightInFrame {
                if event.type == EventType.key, event.code == triggerCode { continue }
                if event.type == EventType.msc, event.code == EventCode.mscScan { continue }
            }
            output.append(event)
            copied += 1
            if event.type == EventType.key { trackKey(event) }
        }
        if copied > 0, endsWithSync { output.append(last) }
        if replay { output.append(contentsOf: Self.replayFrames(button: triggerCode ?? EventCode.btnRight, seconds: last.seconds, microseconds: last.microseconds)) }
        return end
    }

    /// Device lost or SYN_DROPPED. Returns `true` if a stroke was active.
    public mutating func cancelStroke() -> Bool {
        let wasActive = tracker.isStrokeActive
        tracker.cancel()
        dropsTriggerButton = false
        isTriggerHeld = false
        return wasActive
    }

    /// The kernel dropped events (SYN_DROPPED): the stroke state and the pressed-key state of the twin
    /// cannot be trusted. Cancels the stroke and appends a release for every key the twin holds down,
    /// followed by a SYN_REPORT. Returns `true` if a stroke was active.
    public mutating func resynchronize(into output: inout [InputEvent]) -> Bool {
        let wasActive = cancelStroke()
        if !pressedKeys.isEmpty {
            for code in pressedKeys {
                output.append(InputEvent(type: EventType.key, code: code, value: 0))
            }
            output.append(.synReport())
            pressedKeys.removeAll(keepingCapacity: true)
        }
        return wasActive
    }

    /// Values: 1 press, 0 release; 2 (autorepeat) changes nothing.
    private mutating func trackKey(_ event: InputEvent) {
        let index = pressedKeys.firstIndex(of: event.code)
        switch event.value {
        case 1:
            if index == nil { pressedKeys.append(event.code) }
        case 0:
            if let index { pressedKeys.remove(at: index) }
        default:
            break
        }
    }

    /// Applies the motion collected so far to the position and feeds it to the tracker as a drag.
    /// The decision is ignored: motion is always forwarded. The feedback becomes the HUD progress.
    private mutating func flush(_ pendingX: inout Double, _ pendingY: inout Double, _ timestamp: Double) {
        guard isTriggerHeld, pendingX != 0 || pendingY != 0 else { return }
        x += pendingX
        y += pendingY
        pendingX = 0
        pendingY = 0
        let outcome = tracker.handleWithFeedback(pointer(.dragged, x, y, timestamp))
        // One bool and one timestamp compare per motion frame; ticks only while the stroke is visible.
        if tracker.isStrokeVisible, trailThrottle.shouldEmit(at: timestamp) {
            trailTick = true
        }
        if case .update(let update) = outcome.feedback {
            if update.isFirst { progress = .visible }
            if let direction = update.addedDirection {
                directions.append(direction)
                progress = .directions(Gesture(directions))
            }
        }
    }

    /// Modifiers of a press of the trigger button: none unless the trigger has modifiers, then the ones read from
    /// the system. `nil` if they cannot be read, so the press passes through.
    private func pressModifiers(_ read: () -> PointerModifiers?) -> PointerModifiers? {
        trigger.requiredModifiers == nil ? [] : read()
    }

    private func pointer(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, _ timestamp: Double, modifiers: PointerModifiers = []) -> PointerEvent {
        PointerEvent(phase, button: trigger.button ?? .secondary, at: GesturePoint(x: x, y: y, timestamp: timestamp), modifiers: modifiers)
    }
}
