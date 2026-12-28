import GestoCore

/// One tutorial window as the controller sees it. AppKit: `AppKitTutorialWindow`; tests use a fake.
@MainActor
protocol TutorialWindowHandle: AnyObject {
    /// Called once when the window is about to close. The controller then drops the handle.
    var onClose: (@MainActor () -> Void)? { get set }
    /// Called with `true` when the window becomes key and `false` when it resigns key.
    var onKeyChange: (@MainActor (Bool) -> Void)? { get set }
    /// Activates the app and brings the window to the front, making it key.
    func show()
    /// Closes the window programmatically; fires `onClose` like a user close.
    func close()
}

/// Creates tutorial windows. Called only when no window is open.
@MainActor
protocol TutorialWindowFactory {
    func makeWindow(model: TutorialModel) -> any TutorialWindowHandle
}

/// Owns at most one tutorial window and its model (issues #98, #99). Nothing exists while closed.
@MainActor
final class TutorialController {
    /// `true` just before a new window is shown, `false` after it closed. Same contract as
    /// `SettingsWindowController.onWindowPresenceChange`.
    var onWindowPresenceChange: (@MainActor (Bool) -> Void)?
    /// The model of the open window; `nil` while closed.
    private(set) var model: TutorialModel?

    private let factory: any TutorialWindowFactory
    private let capture: GestureCaptureController
    private let onboarding: TutorialOnboarding
    private let exercises: @MainActor () -> [TutorialExercise]
    /// The triggers the user chose; handed to every new model (issues #279, #378).
    private let triggers: @MainActor () -> GestureTriggers
    private var window: (any TutorialWindowHandle)?

    init(
        factory: any TutorialWindowFactory,
        capture: GestureCaptureController,
        onboarding: TutorialOnboarding = TutorialOnboarding(),
        exercises: @escaping @MainActor () -> [TutorialExercise],
        triggers: @escaping @MainActor () -> GestureTriggers = { GestureTriggers(.secondaryButtonDrag) }
    ) {
        self.factory = factory
        self.capture = capture
        self.onboarding = onboarding
        self.exercises = exercises
        self.triggers = triggers
    }

    /// True while a window exists.
    var isWindowOpen: Bool {
        window != nil
    }

    /// First-run start (issue #98): does nothing if a window is open, the tutorial already
    /// ended once, or the permission is missing.
    func startIfNeeded(isPermissionGranted: Bool) {
        guard window == nil, onboarding.shouldStart(isPermissionGranted: isPermissionGranted) else { return }
        start()
    }

    /// Shows the open window, or opens a fresh tutorial at step 1 regardless of the flag.
    /// Entry point for "Tutorial erneut starten" (issue #103).
    func start() {
        if let window {
            window.show()
            return
        }
        let model = TutorialModel(progress: TutorialProgress(basicExercises: exercises()), capture: capture, triggers: triggers)
        model.onFinish = { [weak self] _ in self?.finish() }
        let handle = factory.makeWindow(model: model)
        handle.onKeyChange = { [weak model] isKey in model?.windowKeyDidChange(isKey) }
        // The identity check ignores a late close of an older window, so it cannot drop a newer one.
        handle.onClose = { [weak self, weak handle] in
            guard let self, let handle, self.window === handle else { return }
            let closedModel = self.model
            // Cleared first, so `finish()` (reached via a skip on close) schedules no second close.
            self.window = nil
            self.model = nil
            closedModel?.windowDidClose()
            self.onWindowPresenceChange?(false)
        }
        window = handle
        self.model = model
        onWindowPresenceChange?(true)
        handle.show()
    }

    /// The gesture input status changed; lets the open tutorial re-arm its capture.
    func inputStatusDidChange() {
        model?.inputDidChange()
    }

    /// The tutorial ended (completed or skipped): set the flag now, close the window one
    /// main-actor turn later so it is never torn down inside its own button action.
    private func finish() {
        onboarding.markFinished()
        guard let handle = window else { return }
        Task { @MainActor [weak handle] in handle?.close() }
    }
}
