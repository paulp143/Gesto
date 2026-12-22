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

    private struct PendingRelease {
        let id: Int
        let timer: any LinuxOneShotTimer
        let action: @MainActor () -> Void
    }

    /// As long as the extension holds its grab for the release at most; after that the action is dropped.
    static let releaseTimeoutMilliseconds = 10_000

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
    /// An action waiting for the modifiers of its trigger to come up.
    private var release: PendingRelease?
    /// Actions whose wait was cancelled by a new press, by the id of the question that lets them run.
    private var settling: [Int: @MainActor () -> Void] = [:]
    /// The trigger the daemon runs, and what the extension was last told to watch for it.
    private var trigger = GestureTrigger.secondaryButtonDrag
    private var watched = ShellTriggerWatch.off
    private var isTriggerSuspended = false
    /// Set from `trigger-down` to `trigger-up`; its timer is the limit of the extension's grab.
    private var heldTimer: (any LinuxOneShotTimer)?
    /// The search menu, which the extension only shows: what the agent does under X11 happens here.
    private lazy var searchMenu = ShellSearchMenu(
        send: { [weak self] in self?.hub?.send($0) },
        reply: { [weak self] in self?.events?.overlayReply($0) },
        hint: { [weak self] in
            self?.hub?.send(.overlay(.hudText($0, milliseconds: LinuxSearchMenu.hintMilliseconds)))
        }
    )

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
                onProbe: { [weak self] in self?.handOver(probe: $0) }
            )
        } else {
            log("XDG_RUNTIME_DIR is not set; the GNOME Shell extension cannot connect")
        }
        sessionWatch = WaylandSessionWatch(environment: environment, onEnd: events.sessionEnded)
        if sessionWatch == nil { log("cannot watch the Wayland session; Gesto does not end with it") }
    }

    func stop() {
        isConnected = false
        // The grab of the extension is gone with the connection: waiting actions are dropped, not run.
        settling.removeAll()
        answerQueries()
        dropRelease()
        watch(.off)
        hub?.stop()
        hub = nil
        sessionWatch?.stop()
        sessionWatch = nil
    }

    func activeWindow() -> ActiveWindow? { window }

    func keyboardLayout() -> DesktopKeyboardLayout? { layout }

    func modifiersHeld(_ completion: @escaping @MainActor (Bool) -> Void) {
        guard isConnected, hub != nil else {
            completion(true)
            return
        }
        ask(completion)
    }

    /// Sends the question "are no modifiers held?" over the main connection, with the time limit of every query.
    /// The caller has checked that the extension is connected.
    private func ask(_ completion: @escaping @MainActor (Bool) -> Void) {
        lastQueryID += 1
        let id = lastQueryID
        let timer = makeTimer()
        queries[id] = Query(timer: timer, completion: completion)
        timer.schedule(afterMilliseconds: Self.modifierTimeoutMilliseconds) { [weak self] in
            self?.answer(id, held: true)
        }
        // Over the main connection: the focus reports before the answer are then already applied.
        hub?.send(.modifiersQuery(id: id, mask: 0))
    }

    /// With the extension, mouse buttons with modifiers, keys and modifiers alone. Without a connection, `pending`
    /// while the user has a copy of the extension: a start or a locked screen must not count as a problem, a missing
    /// extension does.
    var triggerAvailability: TriggerAvailability {
        if isConnected { return .available([.modifiedButtons, .keys]) }
        return isExtensionInstalled() ? .pending : .available([])
    }

    func sendOverlay(_ message: DaemonToAgent) {
        switch message {
        case .searchMenuOpen(let items): searchMenu.open(items)
        case .searchMenuClose: searchMenu.close()
        default: hub?.send(.overlay(message))
        }
    }

    func useTrigger(_ trigger: GestureTrigger) {
        self.trigger = trigger
        updateWatch()
    }

    /// A pause releases every grab and binding of the extension; nothing waits any more.
    func suspendTrigger() {
        isTriggerSuspended = true
        dropRelease()
        updateWatch()
    }

    func resumeTrigger() {
        isTriggerSuspended = false
        updateWatch()
    }

    /// A new press runs a waiting action as soon as the extension let go of its grab, as under X11. The cancel goes
    /// over the socket and the keys of the action over uinput, so the keys could still meet the grab. A question
    /// behind the cancel on the same connection tells: the action runs with the answer, whatever it is, or when the
    /// time limit of every query is over. Without a connection the action is dropped.
    func strokePressed() {
        // The extension closes its menus at a new stroke; the selected text must not stay here either.
        searchMenu.close()
        runSettling()
        guard let pending = endRelease() else { return }
        hub?.send(.modifiersWaitCancel(id: pending.id))
        guard isConnected, hub != nil else { return }
        let id = lastQueryID + 1
        settling[id] = pending.action
        ask { [weak self] _ in self?.settled(id) }
    }

    /// Without a connection the action is dropped: nothing may be sent without knowing that the modifiers are up.
    func whenReleased(_ modifiers: PointerModifiers, _ action: @escaping @MainActor () -> Void) {
        // The action of the gesture before is older and goes first.
        runSettling()
        dropRelease()
        guard isConnected, let hub else { return }
        lastQueryID += 1
        let id = lastQueryID
        let timer = makeTimer()
        release = PendingRelease(id: id, timer: timer, action: action)
        timer.schedule(afterMilliseconds: Self.releaseTimeoutMilliseconds) { [weak self] in
            self?.dropRelease()
        }
        hub.send(.modifiersWait(id: id, mask: Int(modifiers.rawValue)))
    }

    /// The extension plays the key itself: it has to release its binding for that moment.
    func replayTriggerKey() -> Bool {
        guard case .key = watched, let hub else { return false }
        hub.send(.triggerReplay)
        return true
    }

    // MARK: Keys and modifiers as the trigger

    private func updateWatch() {
        guard isConnected, !isTriggerSuspended else {
            watch(.off)
            return
        }
        switch trigger.input {
        case .button: watch(.off)
        case .key(let key): watch(.key(code: key.code, mask: Int(trigger.modifiers.rawValue)))
        case .modifiers: watch(.modifiers(mask: Int(trigger.modifiers.rawValue)))
        }
    }

    /// Tells the extension only about changes. A key that is held at a change never comes up for the daemon.
    private func watch(_ next: ShellTriggerWatch) {
        guard next != watched else { return }
        cancelHeld()
        watched = next
        if isConnected { hub?.send(.triggerWatch(next)) }
    }

    private func triggerDown() {
        guard heldTimer == nil, let input = keyInput(isDown: true) else { return }
        let timer = makeTimer()
        heldTimer = timer
        // The extension lets go of its grab after this long and reports no release.
        timer.schedule(afterMilliseconds: Self.releaseTimeoutMilliseconds) { [weak self] in
            self?.cancelHeld()
        }
        events?.keyInput(input)
    }

    private func triggerUp() {
        guard let timer = heldTimer, let input = keyInput(isDown: false) else { return }
        timer.cancel()
        heldTimer = nil
        events?.keyInput(input)
    }

    private func cancelHeld() {
        guard let timer = heldTimer else { return }
        timer.cancel()
        heldTimer = nil
        events?.keyStrokeCancelled()
    }

    /// The same inputs as under X11. The key code is the configured one: the extension never sends any.
    private func keyInput(isDown: Bool) -> TriggerKeyInput? {
        switch watched {
        case .off: nil
        case .key(let code, _):
            isDown ? .keyDown(code: code, modifiers: trigger.modifiers, isRepeat: false) : .keyUp(code: code)
        case .modifiers: .modifiersChanged(isDown ? trigger.modifiers : [])
        }
    }

    // MARK: Waiting for the release

    private func endRelease() -> PendingRelease? {
        guard let pending = release else { return nil }
        release = nil
        pending.timer.cancel()
        return pending
    }

    private func dropRelease() {
        guard let pending = endRelease() else { return }
        hub?.send(.modifiersWaitCancel(id: pending.id))
    }

    /// The question behind a cancel was answered, or its time is over.
    private func settled(_ id: Int) {
        settling.removeValue(forKey: id)?()
    }

    /// Runs the actions that still wait for the answer to their question, oldest first, and drops the questions.
    private func runSettling() {
        for id in settling.keys.sorted() {
            if let query = queries.removeValue(forKey: id) { query.timer.cancel() }
            settled(id)
        }
    }

    private func released(_ id: Int) {
        guard release?.id == id else { return }
        endRelease()?.action()
    }

    // MARK: Extension

    private func connectionChanged(_ connected: Bool) {
        guard connected != isConnected else { return }
        isConnected = connected
        // The compositor's socket may not have been there at the start; the extension proves it is now.
        if connected, sessionWatch == nil, let events {
            sessionWatch = WaylandSessionWatch(environment: environment, onEnd: events.sessionEnded)
        }
        if !connected {
            // Also a locked screen: nothing of the selection is kept.
            searchMenu.close()
            // Also the actions that wait for the answer to their question.
            settling.removeAll()
            answerQueries()
            // The extension is gone and with it its grab; the action is dropped.
            _ = endRelease()
            watch(.off)
            window = nil
            identifier = nil
            layout = nil
            // Also without a known app before: this closes open menus.
            events?.appChanged(nil)
            events?.layoutChanged()
        }
        // The extension draws everything the agent draws and shows both menus.
        events?.overlayReadinessChanged(connected
            ? OverlayRouter.Readiness(hud: true, trail: true, menus: true) : OverlayRouter.Readiness())
        events?.capabilitiesChanged()
    }

    private func handle(_ message: ShellToDaemon) {
        switch message {
        case .focus(let focused):
            apply(focused)
        case .focusNone:
            if window != nil { dropRelease() }
            window = nil
            changeApp(to: nil)
        case .layout(let name, let variant):
            layout = name.isEmpty ? nil : DesktopKeyboardLayout(names: [name], variant: variant)
            events?.layoutChanged()
        case .modifiersMatch(let id, let matches):
            // The question was "are no modifiers held?".
            answer(id, held: !matches)
        case .modifiersReleased(let id):
            released(id)
        case .triggerDown:
            triggerDown()
        case .triggerUp:
            triggerUp()
        case .triggerUnavailable:
            if watched != .off { events?.triggerUnavailable() }
        case .functionMenuChoose(let menuID, let row):
            events?.overlayReply(.functionMenuChoose(id: menuID, index: row))
        case .selection, .selectionNone, .searchMenuChoose, .searchMenuClosed, .uriLaunchFailed, .filesLaunchFailed:
            searchMenu.handle(message)
        default:
            // The probe's hello is the hub's business.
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
        // A waiting action was meant for the window before.
        if isNewWindow { dropRelease() }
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

    // MARK: Probe connection

    /// The extension's second connection goes to the input source, which owns it from here on.
    private func handOver(probe descriptor: Int32?) {
        if let events {
            events.probeChanged(descriptor)
        } else if let descriptor {
            _ = close(descriptor)
        }
    }
}
#endif
