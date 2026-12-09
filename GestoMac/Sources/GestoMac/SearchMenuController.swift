import ApplicationServices
import GestoCore

/// Connects the search menu gesture to the panel and the launcher (issue #229).
///
/// The event tap calls `requestOpen` inside its callback. The selection is read in a deferred main-actor
/// task, so the tap callback itself does not wait. The read still runs on the main thread with a 100 ms
/// budget (see `FocusedSelectionReader`); a hung source app can delay the main thread by up to that
/// budget. A generation counter drops every request that a later trigger press, app switch or pause
/// has overtaken. Nothing is stored between requests: the query
/// lives only in the content handed to `open`.
@MainActor
final class SearchMenuController {
    private let selectedText: any SelectedTextSource
    private let entries: @MainActor () -> [SearchMenuEntry]
    private let origin: @MainActor (_ anchor: GesturePoint, _ rowCount: Int) -> GesturePoint
    private let open: @MainActor (SearchMenuContent, GesturePoint, Gesture) -> Void
    private let launcher: any SearchLaunching
    /// The focused element at the time the menu opened: the element the selection came from.
    private let sourceElement: @MainActor () -> AXUIElement?
    private var openedSource: AXUIElement?
    /// Incremented by every request and every cancel; a read only opens the menu if it is still current.
    private var generation = 0

    init(
        selectedText: any SelectedTextSource,
        entries: @escaping @MainActor () -> [SearchMenuEntry],
        origin: @escaping @MainActor (_ anchor: GesturePoint, _ rowCount: Int) -> GesturePoint,
        open: @escaping @MainActor (SearchMenuContent, GesturePoint, Gesture) -> Void,
        launcher: any SearchLaunching,
        sourceElement: @escaping @MainActor () -> AXUIElement? = { nil }
    ) {
        self.selectedText = selectedText
        self.entries = entries
        self.origin = origin
        self.open = open
        self.launcher = launcher
        self.sourceElement = sourceElement
    }

    /// Called inside the tap callback. Starts the read; the menu opens only if there is text to search for.
    func requestOpen(for gesture: Gesture, at anchor: GesturePoint) {
        generation += 1
        openedSource = nil
        let current = generation
        Task { @MainActor in
            guard current == generation,
                  let text = selectedText.selectedText(),
                  let query = SearchQuery(selection: text),
                  let content = SearchMenuContent(entries: entries(), query: query) else { return }
            // Read right after the selection, so both refer to the same focus.
            openedSource = sourceElement()
            open(content, origin(anchor, content.entries.count), gesture)
        }
    }

    /// Called inside the tap callback. The launch runs deferred, so the tap callback returns at once.
    func select(_ selection: SearchMenuSelection) {
        let source = openedSource
        Task { @MainActor in
            launcher.launch(selection, sourceElement: source)
        }
    }

    /// A pending read must not open a menu any more: an app switch, a trigger press, or a pause.
    func cancelPendingOpen() {
        generation += 1
        openedSource = nil
    }
}
