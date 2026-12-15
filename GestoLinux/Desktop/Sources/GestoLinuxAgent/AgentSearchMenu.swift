#if os(Linux)
import CGestoGtk
import Glibc
import GestoAgentProtocol
import GestoLinuxKit

/// The search menu in the agent (issue #230): reads the PRIMARY selection, shows the popover at the pointer and
/// acts on the choice. The rules live in `SearchMenuSession`; this class only connects them to the C layer.
///
/// Everything runs on the GLib main thread, so the class is not isolated and uses no Swift concurrency. The C layer
/// calls back through function pointers whose context is this object, retained once per read and once per menu.
/// The selected text is never logged or printed, and neither is its length.
final class AgentSearchMenu {
    private let isAvailable: Bool
    private let send: (AgentToDaemon) -> Void
    private let hint: (String) -> Void
    private var session = SearchMenuSession()

    /// `isAvailable` is false without X11; every call that needs the menu then does nothing.
    init(isAvailable: Bool, send: @escaping (AgentToDaemon) -> Void, hint: @escaping (String) -> Void) {
        self.isAvailable = isAvailable
        self.send = send
        self.hint = hint
    }

    /// Reads the selection for a menu with `items` and shows the menu if there is usable text.
    func open(_ items: [SearchMenuItem]) {
        guard isAvailable else { return }
        // An old menu still open would report `closed` while the new one is shown and drop the new query.
        gesto_search_menu_close()
        let token = session.begin(items)
        let box = Unmanaged.passRetained(TokenBox(menu: self, token: token)).toOpaque()
        gesto_primary_read(
            Int32(PrimarySelectionText.maximumBytes),
            PrimarySelectionText.readTimeoutMilliseconds,
            { context, bytes, length, truncated in
                guard let context else { return }
                let box = Unmanaged<TokenBox>.fromOpaque(context).takeUnretainedValue()
                var read: [UInt8]?
                if length >= 0, let bytes { read = Array(UnsafeBufferPointer(start: bytes, count: Int(length))) }
                box.menu.selectionRead(token: box.token, bytes: read, truncated: truncated != 0)
            },
            box,
            { context in
                if let context { Unmanaged<TokenBox>.fromOpaque(context).release() }
            }
        )
    }

    /// Closes the menu, cancels a running read and drops the query.
    func close() {
        guard isAvailable else { return }
        gesto_primary_read_cancel()
        gesto_search_menu_close()
        session.close()
    }

    /// Opens a new Files window; a failure goes back to the daemon, which is waiting for the window.
    func launchFiles() {
        if gesto_open_files_window(LinuxSearchMenu.filesTitle) != 1 {
            send(.filesLaunchFailed)
            hint(LinuxSearchMenu.openFailedHint)
        }
    }

    private func selectionRead(token: UInt64, bytes: [UInt8]?, truncated: Bool) {
        guard let titles = session.selectionRead(token: token, bytes: bytes, truncated: truncated) else { return }
        guard show(titles) else {
            session.close()
            return
        }
    }

    private func show(_ titles: [String]) -> Bool {
        var pointers: [UnsafeMutablePointer<CChar>?] = titles.map { strdup($0) }
        defer { for pointer in pointers { free(pointer) } }
        // A failed `strdup` leaves a nil entry (the defer frees the others): the menu is not shown then.
        guard !pointers.contains(where: { $0 == nil }) else {
            session.close()
            return false
        }
        let context = Unmanaged.passRetained(self).toOpaque()
        let shown = pointers.withUnsafeMutableBufferPointer { buffer in
            buffer.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: buffer.count) { rebound in
                gesto_search_menu_show(
                    rebound,
                    Int32(buffer.count),
                    { context, index in
                        guard let context else { return }
                        Unmanaged<AgentSearchMenu>.fromOpaque(context).takeUnretainedValue().choose(Int(index))
                    },
                    { context in
                        guard let context else { return }
                        Unmanaged<AgentSearchMenu>.fromOpaque(context).takeUnretainedValue().session.close()
                    },
                    context,
                    { context in
                        if let context { Unmanaged<AgentSearchMenu>.fromOpaque(context).release() }
                    }
                )
            }
        }
        return shown == 1
    }

    private func choose(_ index: Int) {
        switch session.choose(index: index) {
        case .web(let urlString):
            // GIO reports a failed launch later; the callback shows the same hint then.
            let context = Unmanaged.passRetained(self).toOpaque()
            let handed = gesto_open_web_uri(
                urlString,
                { context in
                    guard let context else { return }
                    Unmanaged<AgentSearchMenu>.fromOpaque(context).takeUnretainedValue().hint(LinuxSearchMenu.openFailedHint)
                },
                context,
                { context in
                    if let context { Unmanaged<AgentSearchMenu>.fromOpaque(context).release() }
                }
            )
            if handed == 0 { hint(LinuxSearchMenu.openFailedHint) }
        case .files(let text):
            send(.searchFiles(query: text))
        case .filesNotTypable:
            hint(LinuxSearchMenu.notTypableHint)
        case nil:
            break
        }
    }

    /// The token of the read travels with it, so a read that finishes after a newer `open` or a `close` is dropped.
    private final class TokenBox {
        let menu: AgentSearchMenu
        let token: UInt64

        init(menu: AgentSearchMenu, token: UInt64) {
            self.menu = menu
            self.token = token
        }
    }
}
#endif
