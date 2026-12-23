import GestoAgentProtocol
import GestoCore

/// The daemon's part of the function menu (issue #318): decides when the menu opens and sends the chosen shortcut
/// into the window it was opened from. The agent never sees a shortcut; it answers with the menu id and the index.
///
/// A choice is sent only if the menu is still the current one and the source window is still active, and no
/// Shift, Ctrl, Alt or AltGr is held (the same rules as the search menu). Otherwise the choice is dropped with a hint.
@MainActor
public final class FunctionMenuCoordinator {
    public enum State: Equatable, Sendable {
        case idle
        /// The menu `id` is shown; `source` is the window it was opened from (0 if unknown).
        case open(id: Int, source: UInt32)
    }

    public private(set) var state: State = .idle
    /// Set from what the drawing target can show: the agent's X11 overlay, or the Shell extension.
    public var isEnabled = false

    private var nextID = 0
    /// Raised by everything that makes a chosen row outdated: a new menu, a new stroke, a stop, or the answer that
    /// already used it. A modifier answer for an older generation is dropped. An app switch deliberately does not
    /// raise it: under GNOME a closing menu can report focus changes by itself, so the window check after the answer
    /// decides.
    private var generation = 0
    /// The entries of the shown menu, in the order the agent got them.
    private var entries: [FunctionMenuEntry] = []
    private let send: @MainActor (DaemonToAgent) -> Void
    private let activeWindow: @MainActor () -> ActiveWindow?
    private let modifiersHeld: ModifierQuery
    private let perform: @MainActor (CustomAction) -> Void
    private let log: @MainActor (String) -> Void

    public init(
        send: @escaping @MainActor (DaemonToAgent) -> Void,
        activeWindow: @escaping @MainActor () -> ActiveWindow?,
        modifiersHeld: @escaping ModifierQuery,
        perform: @escaping @MainActor (CustomAction) -> Void,
        log: @escaping @MainActor (String) -> Void
    ) {
        self.send = send
        self.activeWindow = activeWindow
        self.modifiersHeld = modifiersHeld
        self.perform = perform
        self.log = log
    }

    /// ↓→↓ was recognized: open the menu of the frontmost app, if it has entries Linux can send.
    public func requestOpen(profile: ActionProfile?) {
        guard isEnabled else {
            log("function menu needs an overlay")
            return
        }
        guard let content = FunctionMenuContent(profile: profile) else { return }
        let shown = LinuxFunctionMenu.entries(for: content)
        guard !shown.isEmpty else { return }
        // The choice goes into this window, so it must be a known normal window (review findings).
        guard let window = activeWindow(), window.isNormal, window.id != 0 else {
            log("function menu: no normal source window")
            return
        }
        nextID &+= 1
        generation &+= 1
        entries = shown
        state = .open(id: nextID, source: window.id)
        send(.functionMenuOpen(id: nextID, items: shown.map(LinuxFunctionMenu.item(for:))))
        log("function menu: \(shown.count) entries")
    }

    /// The agent reports a chosen row of menu `menuID`.
    public func chosen(menuID: Int, index: Int) {
        guard case .open(let id, let source) = state, id == menuID, entries.indices.contains(index) else {
            log("function menu: choice ignored")
            return
        }
        let entry = entries[index]
        closeWithoutMessage()
        let asked = generation
        modifiersHeld { [weak self] held in
            guard let self else { return }
            guard self.generation == asked else {
                self.log("function menu: something newer happened, choice dropped")
                return
            }
            // A second answer for the same choice must not send the shortcut again.
            self.generation &+= 1
            self.performChoice(entry.action, into: source, modifiersHeld: held)
        }
    }

    /// The answer is in: look at the window as it is now, then send the shortcut.
    private func performChoice(_ action: CustomAction, into source: UInt32, modifiersHeld: Bool) {
        // Every way a choice is dropped leaves a line in the log, and none carries a title, keys or a window name: a
        // choice that does nothing must be traceable from the log alone.
        let current = activeWindow()
        guard source != 0, let current, current.id == source else {
            let reason = source != 0 && current == nil ? "no window in focus" : "the window changed"
            log("function menu: \(reason), nothing sent")
            send(.hudText(LinuxFunctionMenu.windowChangedHint, milliseconds: LinuxFunctionMenu.hintMilliseconds))
            return
        }
        guard !modifiersHeld else {
            log("function menu: modifiers held, nothing sent")
            send(.hudText(LinuxFunctionMenu.releaseModifiersHint, milliseconds: LinuxFunctionMenu.hintMilliseconds))
            return
        }
        perform(action)
        log("function menu: shortcut handed to the keyboard")
    }

    /// A new stroke began: the agent closes the menu itself, so the daemon only forgets it.
    public func strokePressed() {
        generation &+= 1
        guard case .open = state else { return }
        closeWithoutMessage()
    }

    /// The focus moved to another app: close the shown menu.
    public func appSwitched() {
        closeOpenMenu()
    }

    /// Pause or lost permission: close the shown menu.
    public func stop() {
        generation &+= 1
        closeOpenMenu()
    }

    private func closeOpenMenu() {
        guard case .open = state else { return }
        closeWithoutMessage()
        send(.functionMenuClose)
    }

    private func closeWithoutMessage() {
        state = .idle
        entries = []
    }
}
