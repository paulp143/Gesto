import CoreGraphics
import GestoCore
import os

/// macOS implementation of `GestureInputSource` based on an active CGEventTap.
///
/// The tap's run-loop source is installed on the main run loop, so the C callback always runs
/// on the main thread and enters the main actor via `MainActor.assumeIsolated`. The hot path
/// does not allocate and does not log.
@MainActor
final class MacGestureEventTap: GestureInputSource {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "eventTap")

    private var tracker: StrokeTracker
    private let onGesture: @MainActor (Gesture) -> Void
    /// Receives live feedback (trail and direction HUD). `nil` disables it; the hot path then
    /// only pays one nil check per event.
    private let feedback: (any GestureFeedbackPresenter)?
    private var machPort: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    /// Keeps `self` alive while the tap holds a raw pointer to it. Released in `stop()`.
    private var retainedSelf: Unmanaged<MacGestureEventTap>?

    #if DEBUG
    /// Active fixture recording (issue #8). `nil` when not recording, which is the only cost on
    /// the hot path in Debug builds.
    private var recorder: StrokeRecorder?
    /// Called once per committed stroke while recording.
    private var onRecordingProgress: (@MainActor (_ strokeCount: Int, _ isFull: Bool) -> Void)?

    /// `true` while a fixture recording runs.
    var isRecording: Bool { recorder != nil }

    /// Starts recording trigger strokes. While recording, recognized gestures do not call
    /// `onGesture`; click replay is unaffected. `onProgress` fires once per committed stroke.
    /// No-op while already recording.
    func startRecording(
        limits: StrokeRecorder.Limits = .default,
        onProgress: @escaping @MainActor (_ strokeCount: Int, _ isFull: Bool) -> Void
    ) {
        guard recorder == nil else { return }
        recorder = StrokeRecorder(limits: limits)
        onRecordingProgress = onProgress
    }

    /// Ends the recording and returns the committed strokes (raw screen points, never logged).
    /// Returns `[]` when not recording. A stroke still in progress is discarded, so it cannot
    /// trigger an action when its button is released after recording ended.
    func stopRecording() -> [[GesturePoint]] {
        let strokes = recorder?.strokes ?? []
        if recorder != nil {
            tracker.cancel()
            feedback?.present(.end(.discarded))
        }
        recorder = nil
        onRecordingProgress = nil
        return strokes
    }
    #endif

    /// - Parameters:
    ///   - feedback: Receives live stroke feedback. Optional; `nil` shows nothing.
    ///   - onGesture: Called synchronously on the main actor for every recognized
    ///     gesture. Must return quickly; it runs inside the event-tap callback.
    init(
        trigger: GestureTrigger = .secondaryButtonDrag,
        configuration: RecognizerConfiguration = .default,
        feedback: (any GestureFeedbackPresenter)? = nil,
        onGesture: @escaping @MainActor (Gesture) -> Void
    ) {
        self.tracker = StrokeTracker(trigger: trigger, configuration: configuration)
        self.feedback = feedback
        self.onGesture = onGesture
    }

    var isRunning: Bool { machPort != nil }

    func start() throws(GestureInputError) {
        guard machPort == nil else { return }
        let retained = Unmanaged.passRetained(self)
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: Self.eventMask(for: tracker.trigger),
            callback: gestureEventTapCallback,
            userInfo: retained.toOpaque()
        ) else {
            retained.release()
            Self.logger.error("Event tap could not be created; Accessibility permission is probably missing")
            throw .eventHookUnavailable
        }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            retained.release()
            Self.logger.error("Run loop source for the event tap could not be created")
            throw .eventHookUnavailable
        }
        // Common modes keep the tap serviced while a menu is tracking.
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        machPort = port
        runLoopSource = source
        retainedSelf = retained
    }

    func stop() {
        guard let port = machPort else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        CFMachPortInvalidate(port)
        machPort = nil
        runLoopSource = nil
        tracker.cancel()
        feedback?.present(.end(.discarded))
        #if DEBUG
        recorder?.cancelStroke()
        #endif
        retainedSelf?.release()
        retainedSelf = nil
    }

    /// Called from the event-tap callback on the main thread. Feeds the tracker and calls
    /// `onGesture` for a recognized gesture. Feedback goes to the presenter first, also while a
    /// fixture recording runs. In Debug builds, delivery is skipped while a fixture recording runs.
    func process(_ event: PointerEvent) -> StrokeDecision {
        let outcome = tracker.handleWithFeedback(event)
        let decision = outcome.decision
        if outcome.feedback != .none {
            feedback?.present(outcome.feedback)
        }
        #if DEBUG
        if recorder != nil {
            record(event, decision: decision)
            // While recording, gestures are captured but never trigger actions (issue #8).
            return decision
        }
        #endif
        if case .deliver(let gesture) = decision {
            onGesture(gesture)
        }
        return decision
    }

    #if DEBUG
    /// Feeds the recorder and reports progress once per committed stroke.
    private func record(_ event: PointerEvent, decision: StrokeDecision) {
        guard recorder?.observe(event, decision: decision) == true, let recorder else { return }
        onRecordingProgress?(recorder.strokeCount, recorder.isFull)
    }
    #endif

    /// macOS disables a tap whose callback was too slow (`timedOut`) or during secure input.
    /// Discards the active stroke (tracker and, in Debug builds, the recorder) and re-enables
    /// the tap. Drag and up events after the recovery pass through until the next trigger down.
    /// Swallowing them could leave a button stuck in the app: a press made while the tap was off
    /// has reached the app, and its up must reach it too. For the discarded stroke itself, the
    /// app only sees an orphan up, which is harmless. A lost up without a disabled tap is handled
    /// by `StrokeTracker`: the next trigger down starts a new stroke (issue #9).
    func recoverFromDisabledTap(timedOut: Bool) {
        tracker.cancel()
        feedback?.present(.end(.discarded))
        #if DEBUG
        recorder?.cancelStroke()
        #endif
        guard let port = machPort else { return }
        CGEvent.tapEnable(tap: port, enable: true)
        Self.logger.warning("Event tap was disabled (\(timedOut ? "timeout" : "user input", privacy: .public)) and re-enabled")
    }

    /// Event types the tap listens to for `trigger`. Everything else never reaches Gesto.
    private static func eventMask(for trigger: GestureTrigger) -> CGEventMask {
        switch trigger {
        case .secondaryButtonDrag:
            (CGEventMask(1) << CGEventType.rightMouseDown.rawValue)
                | (CGEventMask(1) << CGEventType.rightMouseDragged.rawValue)
                | (CGEventMask(1) << CGEventType.rightMouseUp.rawValue)
        }
    }
}

/// C callback of the event tap. Runs on the main thread because the run-loop source is only
/// added to the main run loop.
private func gestureEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<MacGestureEventTap>.fromOpaque(refcon).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        let timedOut = type == .tapDisabledByTimeout
        MainActor.assumeIsolated { tap.recoverFromDisabledTap(timedOut: timedOut) }
        return Unmanaged.passUnretained(event)
    }
    if CGEventBridge.isSynthetic(event) {
        return Unmanaged.passUnretained(event)
    }
    guard let input = CGEventBridge.pointerEvent(type: type, location: event.location, timestamp: event.timestamp) else {
        return Unmanaged.passUnretained(event)
    }
    let decision = MainActor.assumeIsolated { tap.process(input) }
    switch decision {
    case .passThrough:
        return Unmanaged.passUnretained(event)
    case .suppress, .deliver:
        return nil
    case .replayClick(let point):
        CGEventBridge.postReplayClick(at: point)
        return nil
    }
}
