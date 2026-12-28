import GestoCore
import Observation

/// State of the open tutorial window (issues #99, #100). Arms the shared gesture capture only
/// while the window is key and an exercise is open; no timers.
@MainActor
@Observable
final class TutorialModel {
    enum Feedback: Equatable {
        case none
        case confirmed(String)
        case hint(String)
    }

    enum Availability: Equatable {
        /// Practice works, or the step has nothing to practice.
        case ready
        /// The window is not key; strokes go to other apps.
        case windowInactive
        /// The tap does not run (paused, no permission, Debug fixture recording).
        case inputUnavailable
    }

    private(set) var progress: TutorialProgress
    private(set) var feedback: Feedback = .none
    private(set) var availability: Availability = .windowInactive
    /// Called once when the tutorial ends: "Fertig" on the last step, "Überspringen", or a close.
    @ObservationIgnored var onFinish: (@MainActor (TutorialEnd) -> Void)?

    @ObservationIgnored private let capture: GestureCaptureController
    @ObservationIgnored private var isWindowKey = false
    /// Bumped on every arm and disarm, so a completion scheduled before a disarm is ignored.
    @ObservationIgnored private var session = 0
    /// The triggers the user chose, read when a hint is shown (issues #279, #378).
    @ObservationIgnored private let triggers: @MainActor () -> GestureTriggers

    init(
        progress: TutorialProgress,
        capture: GestureCaptureController,
        triggers: @escaping @MainActor () -> GestureTriggers = { GestureTriggers(.secondaryButtonDrag) }
    ) {
        self.progress = progress
        self.capture = capture
        self.triggers = triggers
    }

    /// The window became (`true`) or stopped being (`false`) the key window.
    func windowKeyDidChange(_ isKey: Bool) {
        isWindowKey = isKey
        if isKey {
            availability = .ready
            rearm(preempt: true)
        } else {
            disarm()
            availability = .windowInactive
        }
    }

    /// The gesture input status changed (pause, permission, tap). Re-arms when possible.
    func inputDidChange() {
        rearm(preempt: false)
    }

    /// "Weiter" / "Fertig". Does nothing while an exercise is open.
    func continueToNextStep() {
        guard progress.continueToNextStep() else { return }
        feedback = .none
        if let end = progress.end {
            disarm()
            onFinish?(end)
        } else {
            rearm(preempt: false)
        }
    }

    /// "Überspringen". Ends the tutorial once.
    func skip() {
        guard progress.skip() else { return }
        feedback = .none
        disarm()
        onFinish?(.skipped)
    }

    /// The window closed. Counts as skipping unless the tutorial already ended.
    func windowDidClose() {
        isWindowKey = false
        skip()
        disarm()
    }

    private func rearm(preempt: Bool) {
        guard isWindowKey, !progress.isFinished, progress.currentExercise != nil else {
            disarm()
            return
        }
        if capture.owner == .tutorial {
            availability = .ready
            return
        }
        // Never take the capture back from a settings recording that started later.
        if !preempt, capture.owner != nil {
            availability = .ready
            return
        }
        session += 1
        let current = session
        let started = capture.beginCapture(owner: .tutorial) { [weak self] result in
            self?.handle(result, session: current)
        }
        availability = started ? .ready : .inputUnavailable
    }

    private func disarm() {
        session += 1
        capture.cancelCapture(owner: .tutorial)
    }

    private func handle(_ result: GestureCapture, session: Int) {
        guard session == self.session else { return }
        let expected = progress.currentExercise
        let attempt = progress.record(result)
        let triggers = triggers()
        if let text = TutorialPresentation.confirmation(for: attempt) {
            feedback = .confirmed(text)
        } else if let text = TutorialPresentation.hint(
            for: attempt, expected: expected, trigger: triggers.first, second: triggers.second
        ) {
            feedback = .hint(text)
        }
        rearm(preempt: false)
    }
}
