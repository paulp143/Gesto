import GestoAgentProtocol

/// The search menu under GNOME Wayland (issue #230): what the agent does under X11, with the Shell extension as the
/// hands. The extension reads the PRIMARY selection, shows the titles and opens the finished address; every rule is
/// the one of `SearchMenuSession`, so nothing is rebuilt in JavaScript. `SearchMenuCoordinator` stays as it is.
///
/// The text is held only while the menu is in use and goes away with a choice, a dismissal and `close`. It is never
/// logged, and the hints contain neither the text nor its length.
@MainActor
public final class ShellSearchMenu {
    private enum State: Equatable {
        case idle
        /// The extension was asked for the selection of request `id`.
        case reading(id: Int)
        /// The titles of request `id` are shown.
        case showing(id: Int)
    }

    private var state = State.idle
    private var session = SearchMenuSession()
    private var token: UInt64 = 0
    private let send: @MainActor (DaemonToShell) -> Void
    private let reply: @MainActor (AgentToDaemon) -> Void
    private let hint: @MainActor (String) -> Void

    public init(
        send: @escaping @MainActor (DaemonToShell) -> Void,
        reply: @escaping @MainActor (AgentToDaemon) -> Void,
        hint: @escaping @MainActor (String) -> Void
    ) {
        self.send = send
        self.reply = reply
        self.hint = hint
    }

    /// Asks the extension for the selection; the menu with `items` follows if there is usable text.
    public func open(_ items: [SearchMenuItem]) {
        token = session.begin(items)
        let id = Int(truncatingIfNeeded: token)
        state = .reading(id: id)
        send(.selectionRead(id: id))
    }

    /// The answers of the extension about the search menu; others are ignored.
    public func handle(_ message: ShellToDaemon) {
        switch message {
        case .selection(let id, let text):
            guard state == .reading(id: id) else { return }
            // The extension cut at a character already.
            let titles = session.selectionRead(token: token, bytes: Array(text.text.utf8), truncated: false)
            guard let titles else {
                discard()
                return
            }
            state = .showing(id: id)
            send(.searchMenuShow(id: id, titles: titles))
        case .selectionNone(let id):
            if state == .reading(id: id) { discard() }
        case .searchMenuChoose(let id, let row):
            guard state == .showing(id: id) else { return }
            choose(row)
        case .searchMenuClosed(let id):
            if state == .showing(id: id) { discard() }
        case .uriLaunchFailed:
            hint(LinuxSearchMenu.openFailedHint)
        case .filesLaunchFailed:
            reply(.filesLaunchFailed)
        default:
            break
        }
    }

    /// Closes the menu, ends a running read and drops the text.
    public func close() {
        guard state != .idle else { return }
        discard()
        send(.searchMenuHide)
    }

    private func choose(_ row: Int) {
        let choice = session.choose(index: row)
        state = .idle
        switch choice {
        case .web(let urlString):
            send(.openURI(PrivateText(urlString)))
        case .files(let text):
            reply(.searchFiles(query: text))
        case .filesNotTypable:
            hint(LinuxSearchMenu.notTypableHint)
        case nil:
            break
        }
    }

    private func discard() {
        session.close()
        state = .idle
    }
}
