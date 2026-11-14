import GestoCore

/// The side of the event tap the settings need for recording a gesture (issue #25).
/// Implemented by `MacGestureEventTap`; faked in tests.
@MainActor
protocol GestureCaptureSource: AnyObject {
    /// `true` while the tap runs and no fixture recording is active.
    var canCapture: Bool { get }
    var isCapturing: Bool { get }
    /// Arms a one-shot capture; a pending one is replaced without being completed. `completion`
    /// runs synchronously inside the tap callback.
    func beginCapture(_ completion: @escaping @MainActor (GestureCapture) -> Void)
    /// Drops a pending capture without completing it.
    func cancelCapture()
}

extension MacGestureEventTap: GestureCaptureSource {}

/// Owned by `AppDelegate`, attached to the event tap after launch (like `StrokeRecordingController`).
/// Hands the capture result to the settings one main-actor turn later, so the settings work
/// never runs inside the event-tap callback.
@MainActor
final class GestureCaptureController {
    /// Name shown in the HUD while a capture waits for its stroke.
    static let hudLabel = "Aufnahme"

    private weak var source: (any GestureCaptureSource)?

    /// Connects the event tap once it exists. Capturing before that does nothing.
    func attach(_ source: any GestureCaptureSource) {
        self.source = source
    }

    /// `true` while a capture waits for its stroke.
    var isCapturing: Bool {
        source?.isCapturing ?? false
    }

    /// Arms a capture. Returns `false` and arms nothing if there is no tap or it cannot capture
    /// (stopped, no permission, fixture recording). `completion` runs once, on the main actor,
    /// after the tap callback returned.
    func beginCapture(_ completion: @escaping @MainActor (GestureCapture) -> Void) -> Bool {
        guard let source, source.canCapture else { return false }
        source.beginCapture { capture in
            Task { @MainActor in completion(capture) }
        }
        return true
    }

    /// Drops a pending capture. Its completion does not run.
    func cancelCapture() {
        source?.cancelCapture()
    }
}
