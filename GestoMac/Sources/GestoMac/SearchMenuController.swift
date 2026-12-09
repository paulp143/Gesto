import ApplicationServices
import GestoCore

/// Connects the search menu gesture to the native menu and the launcher (issue #229).
///
/// The event tap calls `requestOpen` inside its callback. The selection is read in a deferred main-actor
/// task, so the tap callback itself does not wait; the read runs on the main thread with a 100 ms budget
/// (see `FocusedSelectionReader`). A generation counter drops a read that a later trigger press, app switch
/// or pause has overtaken.
///
/// The focused element is captured together with the menu, and each chosen entry carries that capture to
/// the launcher. So a right-click on a menu item (which is also a trigger press) cannot drop the source
/// guard, and cancelling a pending read never affects a menu that is already shown.
@MainActor
final class SearchMenuController {
    private let selectedText: any SelectedTextSource
    private let entries: @MainActor () -> [SearchMenuEntry]
    private let open: @MainActor (SearchMenuContent, GesturePoint, Gesture, @escaping @MainActor (SearchMenuSelection) -> Void) -> Void
    private let launcher: any SearchLaunching
    /// The focused element at the time the menu opened: the element the selection came from.
    private let sourceElement: @MainActor () -> AXUIElement?
    /// Incremented by every request and every cancel; a read only opens the menu if it is still current.
    private var generation = 0

    init(
        selectedText: any SelectedTextSource,
        entries: @escaping @MainActor () -> [SearchMenuEntry],
        open: @escaping @MainActor (SearchMenuContent, GesturePoint, Gesture, @escaping @MainActor (SearchMenuSelection) -> Void) -> Void,
        launcher: any SearchLaunching,
        sourceElement: @escaping @MainActor () -> AXUIElement? = { nil }
    ) {
        self.selectedText = selectedText
        self.entries = entries
        self.open = open
        self.launcher = launcher
        self.sourceElement = sourceElement
    }

    /// Called inside the tap callback. Starts the read; the menu opens only if there is text to search for.
    func requestOpen(for gesture: Gesture, at anchor: GesturePoint) {
        generation += 1
        let current = generation
        Task { @MainActor in
            guard current == generation,
                  let text = selectedText.selectedText(),
                  let query = SearchQuery(selection: text),
                  let content = SearchMenuContent(entries: entries(), query: query) else { return }
            // Read right after the selection, so both refer to the same focus.
            let source = sourceElement()
            open(content, anchor, gesture) { [weak self] selection in
                self?.select(selection, sourceElement: source)
            }
        }
    }

    /// Called when the user chose an entry. The launch runs deferred, so the caller returns at once.
    func select(_ selection: SearchMenuSelection, sourceElement source: AXUIElement?) {
        Task { @MainActor in
            launcher.launch(selection, sourceElement: source)
        }
    }

    /// A pending read must not open a menu any more: an app switch, a trigger press, or a pause.
    /// A menu that is already shown keeps its choices.
    func cancelPendingOpen() {
        generation += 1
    }
}
