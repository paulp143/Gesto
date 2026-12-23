import GestoAgentProtocol
import GestoCore

/// A timer that fires once; a new `schedule` replaces the one that is waiting (issue #230). The daemon's
/// implementation sleeps in a task; tests drive a fake one.
@MainActor
public protocol LinuxOneShotTimer: AnyObject {
    func schedule(afterMilliseconds: Int, _ action: @escaping @MainActor () -> Void)
    func cancel()
}

/// Asks whether a modifier key is held and hands the answer to the completion, at once or later. `true` also if the
/// state is unknown.
public typealias ModifierQuery = @MainActor (@escaping @MainActor (Bool) -> Void) -> Void

/// The daemon's part of the search menu (issue #230): decides when the menu opens and, for the „Dateien" row, opens a
/// Files window and types the query into it. Everything the world does goes through closures, so every transition is
/// tested without X11, uinput or a clock.
///
/// Typing is the risky part: a key press goes to whichever window has the focus. So the query is typed only when the
/// Files window itself is active (`_NET_ACTIVE_WINDOW` and `WM_CLASS`, `FilesWindowRule`), is not the window the menu
/// came from, and has stayed active for `settleMilliseconds`; any doubt fails closed with a hint and the text is
/// dropped. Neither logs nor hints contain the text, not even its length.
@MainActor
public final class SearchMenuCoordinator {
    public enum State: Equatable, Sendable {
        case idle
        /// The menu was asked for; the agent reads the selection and shows it. `source` is the active window at that time.
        case menuRequested(source: UInt32)
        /// The Files window was asked for; waiting for it to become active.
        case waitingForFiles(source: UInt32)
        /// A Files window is active; waiting a moment to see that it stays so.
        case settling(window: UInt32)
    }

    /// How long a new Files window may take to become active.
    public static let activationDeadlineMilliseconds = 3000
    /// How long that window must stay active before the text is typed.
    public static let settleMilliseconds = 250

    public private(set) var state: State = .idle {
        didSet { stateChanges &+= 1 }
    }
    /// Counts the state changes, so a late modifier answer for an older state is recognized.
    private var stateChanges = 0
    /// `false` if nothing can show the menu: no agent under X11, no extension under GNOME Wayland.
    public var isEnabled = false
    /// The layout to type with; `nil` if it is unknown or unsupported (`XKBLayoutNames.textLayout`).
    public var textLayout: LinuxKeyboardLayout?

    private let send: @MainActor (DaemonToAgent) -> Void
    private let activeWindow: @MainActor () -> ActiveWindow?
    private let type: @MainActor ([LinuxKeyStroke]) -> Bool
    /// Answers `true` while Shift, Ctrl, Alt, AltGr or Super is held, or if that is unknown: a held modifier would change
    /// what the typed keys mean, so the text is typed only when none is held. The answer may come later.
    private let modifiersHeld: ModifierQuery
    private let timer: any LinuxOneShotTimer
    private let log: @MainActor (String) -> Void
    /// The window the menu was opened from; the Files window must be another one.
    private var sourceWindow: UInt32 = 0
    /// Ctrl+F and the text, typed once the Files window has settled.
    private var pending: [LinuxKeyStroke] = []

    public init(send: @escaping @MainActor (DaemonToAgent) -> Void,
                activeWindow: @escaping @MainActor () -> ActiveWindow?,
                type: @escaping @MainActor ([LinuxKeyStroke]) -> Bool,
                modifiersHeld: @escaping ModifierQuery,
                timer: any LinuxOneShotTimer,
                log: @escaping @MainActor (String) -> Void) {
        self.send = send
        self.activeWindow = activeWindow
        self.type = type
        self.modifiersHeld = modifiersHeld
        self.timer = timer
        self.log = log
    }

    // MARK: Opening the menu

    /// The ↓→ gesture: asks the agent to read the selection and show the rows. Nothing happens without rows.
    public func requestOpen(_ settings: GestoSettings) {
        guard isEnabled else {
            log("search menu needs an overlay")
            return
        }
        let items = LinuxSearchMenu.items(for: settings)
        guard !items.isEmpty else { return }
        cancelPending()
        let source = activeWindow()?.id ?? 0
        sourceWindow = source
        state = .menuRequested(source: source)
        send(.searchMenuOpen(items))
    }

    /// The right button went down: a new stroke. The agent closes its menu itself (`strokeBegin`).
    public func strokePressed() {
        switch state {
        case .idle: break
        case .menuRequested: state = .idle
        case .waitingForFiles, .settling: cancel(hint: LinuxSearchMenu.filesNotReadyHint)
        }
    }

    /// The active app changed. While the menu is open this closes it; while a Files window is awaited it is expected.
    public func appSwitched() {
        guard case .menuRequested = state else { return }
        send(.searchMenuClose)
        state = .idle
    }

    /// The gestures stop (paused, permission lost): drop everything.
    public func stop() {
        guard state != .idle else { return }
        cancelPending()
        send(.searchMenuClose)
    }

    // MARK: The Files row

    /// The agent says that „Dateien" was chosen. Checks in this order; every refusal ends the request.
    public func filesRequested(query: String) {
        guard case .menuRequested(let source) = state else {
            log("search: files request ignored")
            return
        }
        guard source != 0 else {
            state = .idle
            log("search: files request ignored")
            return
        }
        guard activeWindow()?.id == source else {
            cancel(hint: LinuxSearchMenu.filesNotReadyHint)
            return
        }
        guard let query = SearchQuery(selection: query) else {
            state = .idle
            log("search: files request ignored")
            return
        }
        guard let layout = textLayout,
              let letterF = LinuxKeyCode.code(for: "f"),
              let strokes = LinuxTextTyping.strokes(for: query.text, layout: layout) else {
            cancel(hint: LinuxSearchMenu.notTypableHint)
            return
        }
        pending = [LinuxKeyStroke(key: letterF, modifiers: [LinuxKeyCode.leftCtrl])] + strokes
        sourceWindow = source
        state = .waitingForFiles(source: source)
        timer.schedule(afterMilliseconds: Self.activationDeadlineMilliseconds) { [weak self] in
            self?.cancel(hint: LinuxSearchMenu.filesNotReadyHint)
        }
        send(.launchFiles)
    }

    /// The agent could not start the Files window.
    public func filesLaunchFailed() {
        guard case .waitingForFiles = state else { return }
        cancel(hint: LinuxSearchMenu.openFailedHint)
    }

    /// The active window changed (`_NET_ACTIVE_WINDOW`).
    public func activeWindowChanged(_ window: ActiveWindow) {
        switch state {
        case .waitingForFiles(let source):
            if FilesWindowRule.accepts(window, source: source) {
                state = .settling(window: window.id)
                timer.schedule(afterMilliseconds: Self.settleMilliseconds) { [weak self] in self?.settle() }
            } else if window.id != source {
                cancel(hint: LinuxSearchMenu.filesNotReadyHint)
            }
        case .settling(let id):
            if window.id != id { cancel(hint: LinuxSearchMenu.filesNotReadyHint) }
        case .idle, .menuRequested:
            break
        }
    }

    // MARK: Internals

    /// The Files window stayed active: ask for the held modifiers, then look once more and type.
    private func settle() {
        guard case .settling(let id) = state else { return }
        let asked = stateChanges
        modifiersHeld { [weak self] held in
            guard let self, self.stateChanges == asked else { return }
            self.typePending(into: id, modifiersHeld: held)
        }
    }

    private func typePending(into id: UInt32, modifiersHeld: Bool) {
        guard let window = activeWindow(), window.id == id, FilesWindowRule.accepts(window, source: sourceWindow) else {
            cancel(hint: LinuxSearchMenu.filesNotReadyHint)
            return
        }
        guard !modifiersHeld else {
            cancel(hint: LinuxSearchMenu.releaseModifiersHint)
            return
        }
        let strokes = pending
        pending = []
        state = .idle
        if type(strokes) {
            // Neither the text nor its length goes into the log.
            log("search: typed into Files")
        } else {
            log("search: typing failed")
            send(.hudText(LinuxSearchMenu.openFailedHint, milliseconds: LinuxSearchMenu.hintMilliseconds))
        }
    }

    /// Ends a running wait without a hint (a new menu replaces it, or the gestures stop).
    private func cancelPending() {
        timer.cancel()
        pending = []
        state = .idle
    }

    private func cancel(hint: String) {
        cancelPending()
        send(.hudText(hint, milliseconds: LinuxSearchMenu.hintMilliseconds))
    }
}
