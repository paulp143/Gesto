#if os(Linux)
import Glibc
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// A GNOME Wayland session: the active window and the layout come from Gesto's Shell extension over `ShellHub`, the
/// end of the session from `WaylandSessionWatch`. Without the extension (not enabled, a locked screen) nothing is
/// known, and the global bindings apply.
@MainActor
final class GnomeDesktop: DesktopBackend {
    static let modifierTimeoutMilliseconds = 300

    /// A modifier query that waits for its answer.
    private struct Query {
        let timer: any LinuxOneShotTimer
        let completion: @MainActor (Bool) -> Void
    }

    private let environment: [String: String]
    private let log: @Sendable (String) -> Void
    /// `--print-active-app`.
    private let dumpsIdentifiers: Bool
    /// Whether an app identifier has a profile, which decides between the identifiers a window reports.
    private let hasProfile: @MainActor (String) -> Bool
    /// Asked without a connection only.
    private let isExtensionInstalled: @MainActor () -> Bool
    private let makeTimer: @MainActor () -> any LinuxOneShotTimer

    private var events: DesktopEvents?
    private var hub: ShellHub?
    private var sessionWatch: WaylandSessionWatch?
    private var isConnected = false
    private var window: ActiveWindow?
    private var identifier: String?
    private var layout: DesktopKeyboardLayout?
    private var queries: [Int: Query] = [:]
    private var lastQueryID = 0
    /// The extension's second connection, held until the input reader takes it (modifier triggers).
    private var probeDescriptor: Int32?

    init(
        environment: [String: String],
        log: @escaping @Sendable (String) -> Void,
        dumpsIdentifiers: Bool,
        hasProfile: @escaping @MainActor (String) -> Bool,
        isExtensionInstalled: (@MainActor () -> Bool)? = nil,
        makeTimer: @escaping @MainActor () -> any LinuxOneShotTimer = { TaskOneShotTimer() }
    ) {
        self.isExtensionInstalled = isExtensionInstalled ?? {
            // Only the user's folder matters here, not where the installation keeps its own.
            GnomeExtensionInstaller(source: "", target: LinuxPaths.gnomeExtensionDirectory(environment: environment))
                .isInstalled
        }
        self.environment = environment
        self.log = log
        self.dumpsIdentifiers = dumpsIdentifiers
        self.hasProfile = hasProfile
        self.makeTimer = makeTimer
    }

    func start(_ events: DesktopEvents) {
        self.events = events
        if let path = LinuxPaths.shellSocket(environment: environment) {
            hub = ShellHub(
                path: path,
                log: log,
                onMessage: { [weak self] in self?.handle($0) },
                onConnectionChange: { [weak self] in self?.connectionChanged($0) },
                onProbe: { [weak self] in self?.replaceProbe($0) }
            )
        } else {
            log("XDG_RUNTIME_DIR is not set; the GNOME Shell extension cannot connect")
        }
        sessionWatch = WaylandSessionWatch(environment: environment, onEnd: events.sessionEnded)
        if sessionWatch == nil { log("cannot watch the Wayland session; Gesto does not end with it") }
    }

    func stop() {
        isConnected = false
        answerQueries()
        hub?.stop()
        hub = nil
        sessionWatch?.stop()
        sessionWatch = nil
        replaceProbe(nil)
    }

    func activeWindow() -> ActiveWindow? { window }

    func keyboardLayout() -> DesktopKeyboardLayout? { layout }

    func modifiersHeld(_ completion: @escaping @MainActor (Bool) -> Void) {
        guard isConnected, let hub else {
            completion(true)
            return
        }
        lastQueryID += 1
        let id = lastQueryID
        let timer = makeTimer()
        queries[id] = Query(timer: timer, completion: completion)
        timer.schedule(afterMilliseconds: Self.modifierTimeoutMilliseconds) { [weak self] in
            self?.answer(id, held: true)
        }
        // Over the main connection: the focus reports before the answer are then already applied.
        hub.send(.modifiersQuery(id: id, mask: 0))
    }

    /// No trigger beyond a mouse button works here yet. Without a connection, `pending` while the user has a copy of
    /// the extension: a start or a locked screen must not count as a problem, a missing extension does.
    var triggerAvailability: TriggerAvailability {
        isConnected || !isExtensionInstalled() ? .available([]) : .pending
    }

    func sendOverlay(_ message: DaemonToAgent) {
        hub?.send(.overlay(message))
    }

    func useTrigger(_ trigger: GestureTrigger) {}
    func suspendTrigger() {}
    func resumeTrigger() {}
    func strokePressed() {}

    /// Drops the action: nothing here watches for the release yet, and without knowing it nothing may be sent. No
    /// trigger with modifiers is offered, so the daemon never asks.
    func whenReleased(_ modifiers: PointerModifiers, _ action: @escaping @MainActor () -> Void) {}

    func replayTriggerKey() -> Bool { false }

    // MARK: Extension

    private func connectionChanged(_ connected: Bool) {
        guard connected != isConnected else { return }
        isConnected = connected
        // The compositor's socket may not have been there at the start; the extension proves it is now.
        if connected, sessionWatch == nil, let events {
            sessionWatch = WaylandSessionWatch(environment: environment, onEnd: events.sessionEnded)
        }
        if !connected {
            answerQueries()
            window = nil
            identifier = nil
            layout = nil
            // Also without a known app before: this closes open menus.
            events?.appChanged(nil)
            events?.layoutChanged()
        }
        // The extension has nothing to draw with yet, so the shell is never ready.
        events?.overlayReadinessChanged(OverlayRouter.Readiness())
        events?.capabilitiesChanged()
    }

    private func handle(_ message: ShellToDaemon) {
        switch message {
        case .focus(let focused):
            apply(focused)
        case .focusNone:
            window = nil
            changeApp(to: nil)
        case .layout(let name, let variant):
            layout = name.isEmpty ? nil : DesktopKeyboardLayout(names: [name], variant: variant)
            events?.layoutChanged()
        case .modifiersMatch(let id, let matches):
            // The question was "are no modifiers held?".
            answer(id, held: !matches)
        default:
            // Triggers, menus and the selection are not used yet.
            break
        }
    }

    private func apply(_ focused: ShellWindow) {
        if dumpsIdentifiers {
            log("active window: wm_class=\(focused.wmClass) instance=\(focused.instance) "
                + "sandbox=\(focused.sandboxAppID) gtk=\(focused.gtkAppID)")
        }
        let app = ShellAppIdentity.identifier(focused) { hasProfile($0) }
        let next = ActiveWindow(id: focused.id, appIdentifier: app, isNormal: focused.isNormal)
        let isNewWindow = next.id != window?.id
        window = next
        // The same order as under X11: the window first, then the app.
        if isNewWindow { events?.windowChanged(next) }
        changeApp(to: app)
    }

    private func changeApp(to app: String?) {
        guard app != identifier else { return }
        identifier = app
        events?.appChanged(app)
    }

    // MARK: Modifier queries

    private func answer(_ id: Int, held: Bool) {
        guard let query = queries.removeValue(forKey: id) else { return }
        query.timer.cancel()
        query.completion(held)
    }

    /// Unknown counts as held.
    private func answerQueries() {
        for id in queries.keys.sorted() { answer(id, held: true) }
    }

    private func replaceProbe(_ descriptor: Int32?) {
        if let probeDescriptor { _ = close(probeDescriptor) }
        probeDescriptor = descriptor
    }
}
#endif
