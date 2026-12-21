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
    /// Incremented by every request and every cancel; an open only happens if it is still current.
    private var generation = 0

    init(
        profile: @escaping @MainActor () -> ActionProfile?,
        open: @escaping @MainActor (FunctionMenuContent, GesturePoint, Gesture, @escaping @MainActor (FunctionMenuEntry) -> Void) -> Void,
        perform: @escaping @MainActor (BoundAction) -> Void
    ) {
        self.profile = profile
        self.open = open
        self.perform = perform
    }

    /// Called inside the tap callback. Captures the profile now and opens the menu on the next main-actor turn,
    /// if the profile has entries.
    func requestOpen(for gesture: Gesture, at anchor: GesturePoint) {
        generation += 1
        let current = generation
        let captured = profile()
        Task { @MainActor [weak self] in
            guard let self, current == self.generation,
                  let content = FunctionMenuContent(profile: captured) else { return }
            self.open(content, anchor, gesture) { [weak self] entry in
                self?.choose(entry)
            }
        }
    }

    /// Performs the chosen shortcut one main-actor turn later, after the menu has closed.
    private func choose(_ entry: FunctionMenuEntry) {
        let perform = self.perform
        let action = BoundAction.custom(entry.action)
        Task { @MainActor in
            perform(action)
        }
    }

    /// App switch, trigger press or pause: a pending open is dropped. A menu that is already shown keeps its entries.
    func cancelPendingOpen() {
        generation += 1
    }
}
