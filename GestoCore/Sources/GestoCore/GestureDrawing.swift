/// Turns a stroke drawn inside a settings dialog into a gesture (issue #343), with the same recognizer as the
/// gestures drawn anywhere else. The points are in the units of the drawing area (pixels on Linux, points on macOS),
/// with the origin at the top left, and the tolerance is the one of `GestoSettings.recognizerConfiguration`.
/// The Linux daemon works on raw counts, four per pixel (`LinuxRecognizerSettings`), so the two are only roughly
/// the same length there. Pure, so it is tested without a UI.
public struct GestureDrawing: Sendable {
    /// The raw value is the phase of the C callback.
    public enum Phase: Int32, Sendable {
        case began = 0, moved, ended, cancelled
    }

    public enum Update: Equatable, Sendable {
        /// Nothing visible changes.
        case none
        /// A direction was added; the whole gesture so far.
        case directions(Gesture)
        /// The stroke is over.
        case finished(GestureCapture)
    }

    private var tracker: StrokeTracker
    private var directions: [Direction] = []
    /// The tracker wants a time per point; only its order matters.
    private var time: Double = 0

    public init(configuration: RecognizerConfiguration) {
        tracker = StrokeTracker(configuration: configuration)
    }

    public mutating func handle(_ phase: Phase, x: Double, y: Double) -> Update {
        guard phase != .cancelled else {
            tracker.cancel()
            directions = []
            return .none
        }
        guard x.isFinite, y.isFinite else { return .none }
        if phase == .began { directions = [] }
        time += 1
        let point = GesturePoint(x: x, y: y, timestamp: time)
        let pointerPhase: PointerEvent.Phase = switch phase {
        case .began: .down
        case .ended: .up
        case .moved, .cancelled: .dragged
        }
        // Every mouse button draws, so the button of the event is the one of the tracker's trigger.
        let outcome = tracker.handleWithFeedback(PointerEvent(pointerPhase, button: .secondary, at: point))
        if let capture = GestureCapture(stroke: outcome, phase: pointerPhase) {
            return .finished(capture)
        }
        guard case .update(let feedback) = outcome.feedback, let added = feedback.addedDirection else { return .none }
        directions.append(added)
        return .directions(Gesture(directions))
    }
}
