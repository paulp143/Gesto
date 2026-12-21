import GestoCore

/// Connects the function menu gesture (↓→↓) to the native menu and the performer (issue #318).
///
/// The event tap calls `requestOpen` inside its callback and the profile is captured right then. The menu opens
/// in a deferred main-actor task, so the tap callback does not wait. A generation counter drops an open that a
/// later trigger press, app switch or pause has overtaken. A chosen entry is performed one main-actor turn later,
/// after the menu has closed, so the keystroke reaches the source app that is in front again (decision 9).
@MainActor
final class FunctionMenuController {
    private let profile: @MainActor () -> ActionProfile?
    private let open: @MainActor (FunctionMenuContent, GesturePoint, Gesture, @escaping @MainActor (FunctionMenuEntry) -> Void) -> Void
    private let perform: @MainActor (BoundAction) -> Void
    /// Bundle identifier of the frontmost app; compared before a choice is performed (security review L2).
    private let frontmostApp: @MainActor () -> String?
    /// Incremented by every request and every cancel; an open only happens if it is still current.
    private var generation = 0

    init(
        profile: @escaping @MainActor () -> ActionProfile?,
        open: @escaping @MainActor (FunctionMenuContent, GesturePoint, Gesture, @escaping @MainActor (FunctionMenuEntry) -> Void) -> Void,
        perform: @escaping @MainActor (BoundAction) -> Void,
        frontmostApp: @escaping @MainActor () -> String? = { nil }
    ) {
        self.profile = profile
        self.open = open
        self.perform = perform
        self.frontmostApp = frontmostApp
    }

    /// Called inside the tap callback. Captures the profile now and opens the menu on the next main-actor turn,
    /// if the profile has entries.
    func requestOpen(for gesture: Gesture, at anchor: GesturePoint) {
        generation += 1
        let current = generation
        // Profile and source app are both captured now, at the gesture, so they describe the same moment (review L-a).
        let captured = profile()
        let source = frontmostApp()
        Task { @MainActor [weak self] in
            guard let self, current == self.generation,
                  let content = FunctionMenuContent(profile: captured) else { return }
            self.open(content, anchor, gesture) { [weak self] entry in
                self?.choose(entry, source: source)
            }
        }
    }

    /// Performs the chosen shortcut one main-actor turn later, after the menu has closed, and only if the source app
    /// is still in front: otherwise the keystroke would reach another app.
    private func choose(_ entry: FunctionMenuEntry, source: String?) {
        let perform = self.perform
        let frontmostApp = self.frontmostApp
        let action = BoundAction.custom(entry.action)
        Task { @MainActor in
            guard let source, frontmostApp() == source else { return }
            perform(action)
        }
    }

    /// App switch, trigger press or pause: a pending open is dropped. A menu that is already shown keeps its entries.
    func cancelPendingOpen() {
        generation += 1
    }
}
