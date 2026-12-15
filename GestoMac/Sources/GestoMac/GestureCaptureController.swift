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

/// Who armed the shared one-shot capture (issue #99). The last owner to arm wins.
@MainActor
enum GestureCaptureOwner: Sendable, Equatable {
    /// A recording in the settings window (issues #25, #71, #73).
    case settings
    /// A practice exercise in the tutorial window (issue #99).
    case tutorial

    /// HUD label while this owner's capture waits for its stroke.
    var hudLabel: String {
        switch self {
        case .settings: GestureCaptureController.hudLabel
        case .tutorial: GestureCaptureController.tutorialHUDLabel
        }
    }
}

/// Owned by `AppDelegate`, attached to the event tap after launch (like `StrokeRecordingController`).
/// Hands the capture result to the settings one main-actor turn later, so the settings work
/// never runs inside the event-tap callback. Two owners share the capture (issue #99): the last
/// one to arm wins, and cancelling is scoped to the owner.
@MainActor
final class GestureCaptureController {
    /// Name shown in the HUD while a capture waits for its stroke.
    static var hudLabel: String { Localization.text(de: "Aufnahme", en: "Recording") }
    /// Name shown in the HUD while a tutorial exercise waits for its stroke (issue #99).
    static var tutorialHUDLabel: String { Localization.text(de: "Übung", en: "Practice") }

    /// The armed capture: who armed it, a token against late tap callbacks, and its completion.
    private struct PendingCapture {
        let owner: GestureCaptureOwner
        let token: UInt64
        let completion: @MainActor (GestureCapture) -> Void
    }

    private weak var source: (any GestureCaptureSource)?
    private var pending: PendingCapture?
    private var nextToken: UInt64 = 0

    /// Connects the event tap once it exists. Capturing before that does nothing.
    func attach(_ source: any GestureCaptureSource) {
        self.source = source
    }

    /// `true` while a capture waits for its stroke.
    var isCapturing: Bool {
        source?.isCapturing ?? false
    }

    /// Owner of the capture that waits for its stroke; `nil` while idle.
    var owner: GestureCaptureOwner? {
        isCapturing ? pending?.owner : nil
    }

    /// Label for the HUD while a capture waits; `nil` while idle.
    var activeHUDLabel: String? {
        owner?.hudLabel
    }

    /// Arms a capture for `owner`. Returns `false` and arms nothing if there is no tap or it cannot
    /// capture (stopped, no permission, fixture recording). `completion` runs once, on the main actor,
    /// after the tap callback returned. A pending capture of the same owner is replaced without being
    /// completed; one of another owner completes with `.interrupted` one main-actor turn later.
    func beginCapture(
        owner: GestureCaptureOwner = .settings,
        _ completion: @escaping @MainActor (GestureCapture) -> Void
    ) -> Bool {
        guard let source, source.canCapture else { return false }
        if let previous = pending, previous.owner != owner, source.isCapturing {
            let interrupted = previous.completion
            Task { @MainActor in interrupted(.interrupted) }
        }
        nextToken &+= 1
        let token = nextToken
        pending = PendingCapture(owner: owner, token: token, completion: completion)
        source.beginCapture { [weak self] capture in
            guard let self, let current = self.pending, current.token == token else { return }
            self.pending = nil
            Task { @MainActor in current.completion(capture) }
        }
        return true
    }

    /// Drops the pending capture unless another owner armed it. Its completion does not run.
    func cancelCapture(owner: GestureCaptureOwner = .settings) {
        if let pending, pending.owner != owner { return }
        pending = nil
        source?.cancelCapture()
    }
}

extension GestureCaptureController {
    /// A settings-owned recording ends with the settings window (⌘W or close, issue #95). A tutorial
    /// capture is untouched, and opening the window cancels nothing.
    func settingsWindowPresenceChanged(isOpen: Bool) {
        guard !isOpen else { return }
        cancelCapture(owner: .settings)
    }
}
