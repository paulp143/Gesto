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
    /// Set from the agent's `ready` (the X11 overlay can show the menu).
    public var isEnabled = false

    private var nextID = 0
    /// The entries of the shown menu, in the order the agent got them.
    private var entries: [FunctionMenuEntry] = []
    private let send: @MainActor (DaemonToAgent) -> Void
    private let activeWindow: @MainActor () -> ActiveWindow?
    private let modifiersHeld: @MainActor () -> Bool
    private let perform: @MainActor (CustomAction) -> Void
    private let log: @MainActor (String) -> Void

    public init(
        send: @escaping @MainActor (DaemonToAgent) -> Void,
        activeWindow: @escaping @MainActor () -> ActiveWindow?,
        modifiersHeld: @escaping @MainActor () -> Bool,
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
            log("function menu needs the X11 overlay")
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
        guard source != 0, activeWindow()?.id == source else {
            send(.hudText(LinuxFunctionMenu.windowChangedHint, milliseconds: LinuxFunctionMenu.hintMilliseconds))
            return
        }
        guard !modifiersHeld() else {
            send(.hudText(LinuxFunctionMenu.releaseModifiersHint, milliseconds: LinuxFunctionMenu.hintMilliseconds))
            return
        }
        perform(entry.action)
    }

    /// A new stroke began: the agent closes the menu itself, so the daemon only forgets it.
    public func strokePressed() {
        guard case .open = state else { return }
        closeWithoutMessage()
    }

    /// The focus moved to another app: close the shown menu.
    public func appSwitched() {
        closeOpenMenu()
    }

    /// Pause or lost permission: close the shown menu.
    public func stop() {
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
