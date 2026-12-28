import CoreGraphics
import GestoCore
import os

/// macOS implementation of `GestureInputSource` based on an active CGEventTap.
///
/// The tap's run-loop source is installed on the main run loop, so the C callback always runs
/// on the main thread and enters the main actor via `MainActor.assumeIsolated`. The hot path
/// does not allocate and does not log.
@MainActor
final class MacGestureEventTap: GestureInputSource {
    private static let logger = Logger(subsystem: "com.gesto.app", category: "eventTap")

    private var tracker: GestureTriggerTracker
    private let onGesture: @MainActor (Gesture) -> Void
    /// App-menu state machine (issues #21, #24). While it is engaged, pointer events go to it first.
    private var menu: AppMenuTracker
    /// Shows the menu panel. `nil` shows nothing.
    private let menuPresenter: (any AppMenuPresenter)?
    /// `true` if `gesture` must open the menu instead of being delivered to `onGesture`.
    private let opensMenu: @MainActor (Gesture) -> Bool
    /// Centre of the menu ring for a gesture that ended at the given point: the point, shifted so
    /// the whole ring is on screen. Called once per opened menu, never per pointer event.
    private let menuCenter: @MainActor (GesturePoint) -> GesturePoint
    private let onMenuSelection: @MainActor (LauncherApp) -> Void
    /// Called with the opening gesture once the ring has actually opened (issue #214).
    private let onMenuOpen: @MainActor (Gesture) -> Void
    /// `true` if `gesture` must open the search menu instead of being delivered to `onGesture`.
    private let opensSearchMenu: @MainActor (Gesture) -> Bool
    /// The search menu gesture was recognized at the given point. The caller reads the selection and
    /// opens the native menu later, never inside this callback.
    private let onSearchMenuRequest: @MainActor (Gesture, GesturePoint) -> Void
    /// `true` if `gesture` must open the function menu instead of being delivered to `onGesture` (issue #318).
    private let opensFunctionMenu: @MainActor (Gesture) -> Bool
    /// The function menu gesture was recognized at the given point. The menu opens later, never inside this callback.
    private let onFunctionMenuRequest: @MainActor (Gesture, GesturePoint) -> Void
    /// Auxiliary tap for Escape, left and other buttons. It exists only while the menu is engaged,
    /// so an idle Gesto never sees keystrokes or left clicks.
    private let menuTapDriver: MenuTapDriver?
    /// The installed auxiliary tap (opaque to this class), `nil` if none.
    private var menuTap: AnyObject?
    /// `true` while the auxiliary tap's callback runs. The tap is then not removed synchronously.
    private var isInMenuTapCallback = false
    /// Creates and removes the stroke tap of a key or modifier trigger. `nil` uses the system tap.
    private let strokeTapDriver: StrokeTapDriver?
    /// The stroke tap (opaque to this class), `nil` until the first key-trigger press and after `stop()`.
    private var strokeTap: AnyObject?
    /// `true` while the stroke tap is enabled, i.e. while a key stroke is active.
    private var strokeTapOn = false
    /// `true` while the stroke tap receives pointer moves and button downs (issue #281).
    var isStrokeTapEnabled: Bool { strokeTapOn }
    /// Receives live feedback (trail and direction HUD). `nil` disables it; the hot path then
    /// only pays one nil check per event.
    private let feedback: (any GestureFeedbackPresenter)?
    private var machPort: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    /// One-shot gesture capture for the settings (issue #25). While set, the next stroke that ends
    /// goes to this handler instead of `onGesture`, and no app sees it. `nil` costs one check per event.
    private var captureHandler: (@MainActor (GestureCapture) -> Void)?
    /// Keeps `self` alive while the tap holds a raw pointer to it. Released in `stop()`.
    private var retainedSelf: Unmanaged<MacGestureEventTap>?
    /// Called for every trigger-button down, before the menu and the tracker see it. Must return quickly.
    private let onTriggerPress: @MainActor () -> Void
    /// Called once for every trigger stroke that ends without reaching `onGesture` (issue #77).
    private let onStrokeWithoutGesture: @MainActor () -> Void
    /// Reads the host of the frontmost browser on a trigger press (issue #111), or host and path while
    /// the block state holds active links. `nil` turns the site rule off, so the press path then pays
    /// one nil check.
    private let siteSource: (any ActiveSiteSource)?
    /// Blocked app, sites and links for the frontmost app. Set by the app delegate on app activation and
    /// settings change (issue #112), never per event.
    var blockState: GestureBlockState
    /// `true` if a press at this point belongs to the gesture dialog. Called per trigger press, never per move.
    private let isGestureDialogFrontmost: @MainActor (GesturePoint) -> Bool

    /// Applies a new tolerance (issue #177). Takes effect at once when no stroke is active, else when the
    /// stroke ends. Called by the app delegate on settings changes, never per event.
    func setRecognizerConfiguration(_ configuration: RecognizerConfiguration) {
        tracker.setConfiguration(configuration)
    }

    /// The triggers that start gesture mode (issues #260, #376).
    var triggers: GestureTriggers { tracker.triggers }

    /// The trigger of the current or last stroke; a swallowed press is replayed with it.
    var strokeTrigger: GestureTrigger { tracker.strokeTrigger }

    /// Switches the triggers (issues #260, #376). Called on settings changes only. A running tap is stopped and
    /// started again, because the event mask depends on the triggers; an active stroke ends with the
    /// switch. Returns `false` if the tap was running and could not be started again.
    @discardableResult
    func setTrigger(_ trigger: GestureTrigger, second: GestureTrigger? = nil) -> Bool {
        let newTriggers = GestureTriggers(trigger, second: second)
        guard newTriggers != tracker.triggers else { return true }
        let wasRunning = isRunning
        if wasRunning { stop() }
        // Its mask belongs to the old triggers; the next key press installs a new one.
        removeStrokeTap()
        // Applies a tolerance that waited for the end of the stroke, so the new tracker gets it.
        tracker.cancel()
        tracker = GestureTriggerTracker(triggers: newTriggers, configuration: tracker.configuration)
        guard wasRunning else { return true }
        do {
            try start()
            return true
        } catch {
            Self.logger.error("Event tap could not be restarted after the trigger changed")
            return false
        }
    }

    #if DEBUG
    /// Active fixture recording (issue #8). `nil` when not recording, which is the only cost on
    /// the hot path in Debug builds.
    private var recorder: StrokeRecorder?
    /// Called once per committed stroke while recording.
    private var onRecordingProgress: (@MainActor (_ strokeCount: Int, _ isFull: Bool) -> Void)?

    /// `true` while a fixture recording runs.
    var isRecording: Bool { recorder != nil }

    /// Starts recording trigger strokes. While recording, recognized gestures do not call
    /// `onGesture`; click replay is unaffected. `onProgress` fires once per committed stroke.
    /// No-op while already recording.
    func startRecording(
        limits: StrokeRecorder.Limits = .default,
        onProgress: @escaping @MainActor (_ strokeCount: Int, _ isFull: Bool) -> Void
    ) {
        guard recorder == nil else { return }
        // A fixture recording and a gesture capture cannot run together.
        interruptCapture()
        recorder = StrokeRecorder(limits: limits)
        onRecordingProgress = onProgress
    }

    /// Ends the recording and returns the committed strokes (raw screen points, never logged).
    /// Returns `[]` when not recording. A stroke still in progress is discarded, so it cannot
    /// trigger an action when its button is released after recording ended.
    func stopRecording() -> [[GesturePoint]] {
        let strokes = recorder?.strokes ?? []
        if recorder != nil {
            tracker.cancel()
            feedback?.present(.end(.discarded))
        }
        recorder = nil
        onRecordingProgress = nil
        return strokes
    }
    #endif

    /// - Parameters:
    ///   - feedback: Receives live stroke feedback. Optional; `nil` shows nothing.
    ///   - menu: The app menu. The default has no apps and never opens.
    ///   - menuPresenter: Shows the menu panel. Optional; `nil` shows nothing.
    ///   - opensMenu: Decides whether a recognized gesture opens the menu. Called once per
    ///     recognized gesture, never per pointer event.
    ///   - menuCenter: Maps the point where the opening gesture ended to the ring centre. The
    ///     tracker hit-tests with this centre, so it must match what the panel draws.
    ///   - onMenuOpen: Called with the opening gesture when the ring actually opens, not when the
    ///     menu has no app to show (issue #214). Never per pointer event.
    ///   - menuTapDriver: Creates and removes the auxiliary tap. `nil` uses the system tap, which
    ///     only exists while this tap is started. Tests pass a fake.
    ///   - onMenuSelection: Called for the app the user clicked in the menu.
    ///   - siteSource: Reads the host of the frontmost browser (issue #111). `nil` turns the site rule off.
    ///   - blockState: Blocked app and sites for the frontmost app. Defaults to nothing blocked.
    ///   - isGestureDialogFrontmost: Lets a press that belongs to the gesture dialog pass through.
    ///   - onGesture: Called synchronously on the main actor for every recognized
    ///     gesture that does not open the menu. Must return quickly; it runs inside the
    ///     event-tap callback.
    init(
        trigger: GestureTrigger = .secondaryButtonDrag,
        secondTrigger: GestureTrigger? = nil,
        configuration: RecognizerConfiguration = .default,
        feedback: (any GestureFeedbackPresenter)? = nil,
        menu: AppMenuTracker = AppMenuTracker(),
        menuPresenter: (any AppMenuPresenter)? = nil,
        opensMenu: @escaping @MainActor (Gesture) -> Bool = { _ in false },
        menuCenter: @escaping @MainActor (GesturePoint) -> GesturePoint = { $0 },
        menuTapDriver: MenuTapDriver? = nil,
        strokeTapDriver: StrokeTapDriver? = nil,
        onMenuSelection: @escaping @MainActor (LauncherApp) -> Void = { _ in },
        onMenuOpen: @escaping @MainActor (Gesture) -> Void = { _ in },
        opensSearchMenu: @escaping @MainActor (Gesture) -> Bool = { _ in false },
        onSearchMenuRequest: @escaping @MainActor (Gesture, GesturePoint) -> Void = { _, _ in },
        opensFunctionMenu: @escaping @MainActor (Gesture) -> Bool = { _ in false },
        onFunctionMenuRequest: @escaping @MainActor (Gesture, GesturePoint) -> Void = { _, _ in },
        siteSource: (any ActiveSiteSource)? = nil,
        blockState: GestureBlockState = .unblocked,
        isGestureDialogFrontmost: @escaping @MainActor (GesturePoint) -> Bool,
        onTriggerPress: @escaping @MainActor () -> Void = {},
        onStrokeWithoutGesture: @escaping @MainActor () -> Void = {},
        onGesture: @escaping @MainActor (Gesture) -> Void
    ) {
        self.tracker = GestureTriggerTracker(triggers: GestureTriggers(trigger, second: secondTrigger), configuration: configuration)
        self.strokeTapDriver = strokeTapDriver
        self.feedback = feedback
        self.menu = menu
        self.menuPresenter = menuPresenter
        self.opensMenu = opensMenu
        self.onMenuOpen = onMenuOpen
        self.opensSearchMenu = opensSearchMenu
        self.onSearchMenuRequest = onSearchMenuRequest
        self.opensFunctionMenu = opensFunctionMenu
        self.onFunctionMenuRequest = onFunctionMenuRequest
        self.menuCenter = menuCenter
        self.menuTapDriver = menuTapDriver
        self.onMenuSelection = onMenuSelection
        self.siteSource = siteSource
        self.blockState = blockState
        self.isGestureDialogFrontmost = isGestureDialogFrontmost
        self.onTriggerPress = onTriggerPress
        self.onStrokeWithoutGesture = onStrokeWithoutGesture
        self.onGesture = onGesture
    }

    var isRunning: Bool { machPort != nil }

    /// What the event-tap callback does with a key or modifier event of a key trigger (issue #281).
    struct KeyEventOutcome: Equatable {
        /// Drop the key event (it belongs to a stroke or was a press that gets replayed).
        let drop: Bool
        /// Replay the trigger key at this point: it was pressed and released without a stroke.
        let replayPoint: GesturePoint?
    }

    /// A key or modifier event for a key or modifier trigger. Called from the event-tap callback on the main
    /// thread. Only the trigger's own key and modifier changes are used; a modifier event is never dropped.
    /// A press that starts a stroke is checked against the blocked apps and sites first (issue #281).
    func processKeyEvent(
        type: CGEventType,
        keyCode: Int64,
        flags: CGEventFlags,
        isRepeat: Bool,
        location: CGPoint,
        timestamp: CGEventTimestamp
    ) -> KeyEventOutcome {
        let passThrough = KeyEventOutcome(drop: false, replayPoint: nil)
        guard let input = CGEventBridge.triggerKeyInput(type: type, keyCode: keyCode, flags: flags, isRepeat: isRepeat) else {
            return passThrough
        }
        let point = CGEventBridge.gesturePoint(location: location, timestamp: timestamp)
        if tracker.wouldBegin(input) {
            // Checked at the start only, as for the pointer trigger. Never while a capture waits (issue #111).
            if isPressBlocked(at: point) {
                discardStrokeReplacedByBlockedPress()
                // As for a blocked pointer press: a quit waiting for its confirmation ends (issue #77).
                onStrokeWithoutGesture()
                return passThrough
            }
            onTriggerPress()
            installStrokeTapIfNeeded()
        }
        let endsStroke: Bool
        switch input {
        case .keyDown:
            endsStroke = false
        case .keyUp, .modifiersChanged:
            endsStroke = true
        }
        let wasActive = tracker.isStrokeActive
        let decision = finish(tracker.handleKey(input, at: point), endsStroke: endsStroke, point: point, event: nil)
        syncStrokeTap(enabled: tracker.isKeyStrokeActive)
        // A key down that cancels a stroke delivers nothing, so report the end of the stroke here (issue #77).
        // Only key downs: a modifier release may end a stroke with a gesture, which `finish` already reports.
        if case .keyDown = input, wasActive, !tracker.isStrokeActive {
            onStrokeWithoutGesture()
        }
        if case .modifiersChanged = input {
            return passThrough
        }
        switch decision {
        case .passThrough:
            return passThrough
        case .replayClick(let replayPoint):
            return KeyEventOutcome(drop: true, replayPoint: replayPoint)
        case .suppress, .deliver:
            return KeyEventOutcome(drop: true, replayPoint: nil)
        }
    }

    /// Pointer moves, button downs and (for modifier triggers) key downs while a key or modifier trigger is held
    /// (issue #281). The stroke tap never swallows an event, so this only feeds the stroke. A button down or
    /// another key interrupts it.
    func processStrokeTapEvent(type: CGEventType, location: CGPoint, timestamp: CGEventTimestamp) {
        let point = CGEventBridge.gesturePoint(location: location, timestamp: timestamp)
        switch type {
        case .mouseMoved:
            _ = finish(tracker.handleMove(to: point), endsStroke: false, point: point, event: nil)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            // Only buttons that are no trigger arrive here (the main tap gets the others), so the value does not matter.
            let outcome = tracker.handleWithFeedback(PointerEvent(.down, button: .primary, at: point))
            _ = finish(outcome, endsStroke: false, point: point, event: nil)
        case .keyDown:
            // Only modifier triggers listen to this: a shortcut such as ⌃⌥← cancels the stroke and reaches the app.
            // The key itself is not read.
            let input = TriggerKeyInput.keyDown(code: TriggerKeyInput.unidentifiedKeyCode, modifiers: [], isRepeat: false)
            let wasActive = tracker.isStrokeActive
            _ = finish(tracker.handleKey(input, at: point), endsStroke: false, point: point, event: nil)
            // The interruption passes the key on and delivers nothing, so report the end of the stroke here (issue #77).
            if wasActive, !tracker.isStrokeActive {
                onStrokeWithoutGesture()
            }
        default:
            break
        }
        syncStrokeTap(enabled: tracker.isKeyStrokeActive)
    }

    /// The system disabled the stroke tap: a key stroke is lost, so it is cancelled. The tap stays off until the
    /// next key-trigger press starts a stroke again (issue #281). A button stroke does not need the tap and goes on.
    func recoverFromDisabledStrokeTap(timedOut: Bool) {
        Self.logger.warning("Stroke tap was disabled (\(timedOut ? "timeout" : "user input", privacy: .public))")
        let lostKeyStroke = tracker.isKeyStrokeActive
        syncStrokeTap(enabled: false)
        guard lostKeyStroke else { return }
        tracker.cancel()
        feedback?.present(.end(.discarded))
        onStrokeWithoutGesture()
    }

    /// Creates the stroke tap on the first key-trigger press. Created disabled; a failed creation is retried at the
    /// next press. Pointer triggers never create it.
    private func installStrokeTapIfNeeded() {
        let triggers = tracker.triggers
        guard strokeTap == nil, triggers.first.isKeyTrigger || triggers.second?.isKeyTrigger == true else { return }
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        strokeTap = (strokeTapDriver ?? .system).install(CGEventBridge.strokeEventMask(for: triggers), userInfo)
    }

    /// Enables the stroke tap while a key stroke is active, disables it otherwise. Only calls the driver on a change.
    private func syncStrokeTap(enabled: Bool) {
        guard let tap = strokeTap, strokeTapOn != enabled else { return }
        (strokeTapDriver ?? .system).setEnabled(tap, enabled)
        strokeTapOn = enabled
    }

    private func removeStrokeTap() {
        guard let tap = strokeTap else { return }
        strokeTap = nil
        strokeTapOn = false
        (strokeTapDriver ?? .system).remove(tap)
    }

    func start() throws(GestureInputError) {
        guard machPort == nil else { return }
        let retained = Unmanaged.passRetained(self)
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventBridge.gestureEventMask(for: tracker.triggers),
            callback: gestureEventTapCallback,
            userInfo: retained.toOpaque()
        ) else {
            retained.release()
            Self.logger.error("Event tap could not be created; Accessibility permission is probably missing")
            throw .eventHookUnavailable
        }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            retained.release()
            Self.logger.error("Run loop source for the event tap could not be created")
            throw .eventHookUnavailable
        }
        // Common modes keep the tap serviced while a menu is tracking.
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        machPort = port
        runLoopSource = source
        retainedSelf = retained
    }

    func stop() {
        // The menu goes first: its auxiliary tap holds an unretained pointer to `self`.
        presentMenu(menu.cancel())
        removeMenuTap()
        // A pending capture ends here: nothing will complete its stroke any more.
        interruptCapture()
        removeStrokeTap()
        guard let port = machPort else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        CFMachPortInvalidate(port)
        machPort = nil
        runLoopSource = nil
        tracker.cancel()
        feedback?.present(.end(.discarded))
        onStrokeWithoutGesture()
        #if DEBUG
        recorder?.cancelStroke()
        #endif
        retainedSelf?.release()
        retainedSelf = nil
    }

    /// Called from the event-tap callback on the main thread. Feeds the tracker and calls
    /// `onGesture` for a recognized gesture. Feedback goes to the presenter first, also while a
    /// fixture recording runs. In Debug builds, delivery is skipped while a fixture recording runs.
    /// A trigger down in a blocked app or on a blocked website passes through (issue #111).
    func process(_ event: PointerEvent) -> StrokeDecision {
        let isTriggerDown = tracker.wouldBegin(event)
        if isTriggerDown {
            onTriggerPress()
        }
        // While the menu is engaged it sees the event first; an event it does not care about
        // continues to the stroke tracker.
        if menu.isEngaged {
            let outcome = menu.handle(event)
            if outcome.disposition != .notHandled {
                // The tracker does not see this press, so a key stroke that it interrupts ends here.
                if event.phase == .down, tracker.isKeyStrokeActive { discardActiveStroke() }
                return apply(outcome)
            }
        }
        // Only the down is checked. Without it the tracker stays idle, so drag and up pass through.
        if isTriggerDown, isPressBlocked(at: event.point) {
            return passThroughBlockedPress()
        }
        let outcome = tracker.handleWithFeedback(event)
        let decision = finish(outcome, endsStroke: event.phase == .up, point: event.point, event: event)
        // A press can end a key stroke, which is the only one that needs the stroke tap.
        if event.phase == .down { syncStrokeTap(enabled: tracker.isKeyStrokeActive) }
        return decision
    }

    /// `true` if a trigger press at `point` must reach the app: in the gesture dialog, a blocked app or on a
    /// blocked website. Never while a capture waits: Gesto's own windows are frontmost then, and Gesto cannot
    /// be blocked.
    private func isPressBlocked(at point: GesturePoint) -> Bool {
        captureHandler == nil
            && (isGestureDialogFrontmost(point) || !blockState.allowsGesture(siteSource: siteSource))
    }

    /// The shared end of the stroke logic for pointer and key events: feedback, capture, delivery and the
    /// stroke-without-gesture reports. `event` is the pointer event for the fixture recorder (`nil` for keys).
    private func finish(_ outcome: StrokeOutcome, endsStroke: Bool, point: GesturePoint, event: PointerEvent?) -> StrokeDecision {
        let decision = outcome.decision
        if outcome.feedback != .none {
            feedback?.present(outcome.feedback)
        }
        #if DEBUG
        if recorder != nil {
            // While recording, gestures are captured but never trigger actions (issue #8).
            if let event {
                record(event, decision: decision)
            }
            return decision
        }
        #endif
        if captureHandler != nil, let capture = GestureCapture(stroke: outcome, endsStroke: endsStroke) {
            let handler = captureHandler
            captureHandler = nil
            handler?(capture)
            onStrokeWithoutGesture()
            // A captured stroke reaches no app: no action, no menu, and a click is not replayed.
            return .suppress
        }
        if case .deliver(let gesture) = decision {
            if opensMenu(gesture) {
                let opened = menu.open(at: menuCenter(point))
                if opened == .none {
                    Self.logger.warning("App menu gesture recognized, but no app is configured or the position is invalid")
                }
                presentMenu(opened)
                if opened != .none {
                    onMenuOpen(gesture)
                }
                syncMenuTap()
                onStrokeWithoutGesture()
            } else if opensSearchMenu(gesture) {
                // The menu opens later, once the selection has been read. The stroke reports no gesture now.
                onSearchMenuRequest(gesture, point)
                onStrokeWithoutGesture()
            } else if opensFunctionMenu(gesture) {
                // The menu opens on a later main-actor turn. The stroke reports no gesture now.
                onFunctionMenuRequest(gesture, point)
                onStrokeWithoutGesture()
            } else {
                onGesture(gesture)
            }
        }
        // Strokes that end without a gesture report once (issue #77): a replayed click, or a
        // discarded (overflowed) stroke on its up event.
        switch decision {
        case .replayClick:
            onStrokeWithoutGesture()
        case .suppress where endsStroke && outcome.feedback == .end(.discarded):
            onStrokeWithoutGesture()
        default:
            break
        }
        return decision
    }

    /// Ends the active stroke without a gesture. Feedback only for a stroke the user has seen; an invisible click
    /// radius stays silent.
    private func discardActiveStroke() {
        let wasVisible = tracker.isStrokeVisible
        tracker.cancel()
        syncStrokeTap(enabled: false)
        if wasVisible {
            feedback?.present(.end(.discarded))
        }
    }

    /// A blocked key press never reaches the tracker, so the other trigger's stroke ends here (issue #376).
    private func discardStrokeReplacedByBlockedPress() {
        guard tracker.triggers.second != nil, tracker.isStrokeActive else { return }
        discardActiveStroke()
    }

    /// Ends a stale stroke (lost up, issue #9) so the blocked press's drags cannot extend it, and
    /// reports the press as a stroke without gesture (cancels a pending quit confirmation, issue #77).
    private func passThroughBlockedPress() -> StrokeDecision {
        if tracker.isStrokeActive {
            discardActiveStroke()
        }
        #if DEBUG
        recorder?.cancelStroke()
        #endif
        onStrokeWithoutGesture()
        return .passThrough
    }

    // MARK: - Gesture capture (issue #25)

    /// `true` while the tap runs and (in Debug builds) no fixture recording is active.
    var canCapture: Bool {
        #if DEBUG
        return isRunning && !isRecording
        #else
        return isRunning
        #endif
    }

    /// `true` while a capture waits for its stroke.
    var isCapturing: Bool { captureHandler != nil }

    /// Arms a one-shot capture: the next stroke that ends (gesture, click or overflow) goes to
    /// `completion`, synchronously inside the tap callback, and is swallowed. An open app menu
    /// closes first. A pending capture is replaced without being completed.
    func beginCapture(_ completion: @escaping @MainActor (GestureCapture) -> Void) {
        dismissMenu()
        captureHandler = completion
    }

    /// Drops a pending capture without completing it.
    func cancelCapture() {
        captureHandler = nil
    }

    /// Ends a pending capture with `.interrupted`.
    private func interruptCapture() {
        guard let handler = captureHandler else { return }
        captureHandler = nil
        handler(.interrupted)
    }

    /// Routes a left or other button event of the auxiliary tap through the menu. Returns
    /// `.passThrough` for events the menu does not care about.
    func menuDecision(for event: PointerEvent) -> StrokeDecision {
        if menu.isEngaged {
            let outcome = menu.handle(event)
            if outcome.disposition != .notHandled { return apply(outcome) }
        }
        return .passThrough
    }

    /// Routes the cancel key (Escape without ⌘, ⌥ or ⌃) through the menu. `true` means the event
    /// must be swallowed.
    func processCancelKey(isDown: Bool) -> Bool {
        let outcome = menu.handleCancelKey(isDown: isDown)
        if outcome.disposition != .notHandled {
            _ = apply(outcome)
            return outcome.disposition == .suppress
        }
        return false
    }

    /// Replaces the apps of the menu, e.g. when the settings change. An open menu closes.
    func setLauncherApps(_ apps: MenuSlots<LauncherApp>) {
        presentMenu(menu.setApps(apps))
        syncMenuTap()
    }

    /// Routes a pointer move through the menu for the hover highlight. Moves are never swallowed.
    func processHover(at point: GesturePoint) {
        if menu.isOpen { presentMenu(menu.hover(at: point)) }
    }

    /// `true` while the app menu is open.
    var isMenuOpen: Bool { menu.isOpen }

    /// `true` while the auxiliary tap exists. Only a started tap installs it.
    var isMenuTapInstalled: Bool { menuTap != nil }

    /// Closes the menu, e.g. on an app switch. Held buttons and keys stay swallowed until released.
    func dismissMenu() {
        presentMenu(menu.dismiss())
        syncMenuTap()
    }

    /// Presents the outcome's feedback, reports a selection, adjusts the auxiliary tap and maps
    /// the disposition to a decision for the tap callback.
    private func apply(_ outcome: AppMenuOutcome) -> StrokeDecision {
        presentMenu(outcome.feedback)
        if let selection = outcome.selection {
            onMenuSelection(selection)
        }
        syncMenuTap()
        switch outcome.disposition {
        case .suppress: return .suppress
        case .passThrough, .notHandled: return .passThrough
        }
    }

    private func presentMenu(_ feedback: AppMenuFeedback) {
        if feedback != .none {
            menuPresenter?.present(feedback)
        }
    }

    /// Installs the auxiliary tap while the menu is engaged and removes it afterwards. If the tap
    /// cannot be created, the menu closes right away: a ring that no click or Escape can reach
    /// would stay on screen.
    private func syncMenuTap() {
        if menu.isEngaged {
            if !installMenuTap() {
                Self.logger.error("Menu event tap could not be created; the menu is closed")
                presentMenu(menu.dismiss())
            }
        } else if isInMenuTapCallback {
            // Never invalidate a tap from inside its own callback: remove it right after.
            Task { [weak self] in self?.removeMenuTapIfIdle() }
        } else {
            removeMenuTap()
        }
    }

    private func removeMenuTapIfIdle() {
        if !menu.isEngaged { removeMenuTap() }
    }

    /// `true` if the auxiliary tap exists afterwards. The system tap needs a started main tap.
    private func installMenuTap() -> Bool {
        if menuTap != nil { return true }
        let driver: MenuTapDriver
        if let menuTapDriver {
            driver = menuTapDriver
        } else if machPort != nil {
            driver = .system
        } else {
            return true
        }
        // `retainedSelf` keeps `self` alive from `start()` to `stop()`, which removes this tap first.
        menuTap = driver.install(CGEventBridge.menuEventMask(for: tracker.triggers), Unmanaged.passUnretained(self).toOpaque())
        return menuTap != nil
    }

    private func removeMenuTap() {
        guard let tap = menuTap else { return }
        menuTap = nil
        (menuTapDriver ?? .system).remove(tap)
    }

    /// Called from the auxiliary tap's callback with plain values taken from the event. `true`
    /// means the event must be swallowed.
    func processMenuTapEvent(
        type: CGEventType,
        keyCode: Int64,
        flags: CGEventFlags,
        location: CGPoint,
        timestamp: CGEventTimestamp,
        buttonNumber: Int64 = 0
    ) -> Bool {
        isInMenuTapCallback = true
        defer { isInMenuTapCallback = false }
        switch type {
        case .mouseMoved:
            let seconds = Double(timestamp) * CGEventBridge.secondsPerTick
            processHover(at: GesturePoint(x: Double(location.x), y: Double(location.y), timestamp: seconds))
            return false
        case .keyDown, .keyUp:
            guard let isDown = CGEventBridge.cancelKeyPhase(type: type, keyCode: keyCode, flags: flags) else {
                return false
            }
            return processCancelKey(isDown: isDown)
        default:
            guard let input = CGEventBridge.pointerEvent(
                type: type, location: location, timestamp: timestamp, buttonNumber: buttonNumber, flags: flags
            ) else {
                return false
            }
            return menuDecision(for: input) != .passThrough
        }
    }

    #if DEBUG
    /// Feeds the recorder and reports progress once per committed stroke.
    private func record(_ event: PointerEvent, decision: StrokeDecision) {
        guard recorder?.observe(event, decision: decision) == true, let recorder else { return }
        onRecordingProgress?(recorder.strokeCount, recorder.isFull)
    }
    #endif

    /// macOS disables a tap whose callback was too slow (`timedOut`) or during secure input.
    /// Discards the active stroke (tracker and, in Debug builds, the recorder) and re-enables
    /// the tap. Drag and up events after the recovery pass through until the next trigger down.
    /// Swallowing them could leave a button stuck in the app: a press made while the tap was off
    /// has reached the app, and its up must reach it too. For the discarded stroke itself, the
    /// app only sees an orphan up, which is harmless. A lost up without a disabled tap is handled
    /// by `StrokeTracker`: the next trigger down starts a new stroke (issue #9).
    func recoverFromDisabledTap(timedOut: Bool) {
        tracker.cancel()
        syncStrokeTap(enabled: false)
        feedback?.present(.end(.discarded))
        onStrokeWithoutGesture()
        // The menu is dropped with everything it swallowed; the auxiliary tap goes away right after.
        presentMenu(menu.cancel())
        Task { [weak self] in self?.removeMenuTapIfIdle() }
        #if DEBUG
        recorder?.cancelStroke()
        #endif
        guard let port = machPort else { return }
        CGEvent.tapEnable(tap: port, enable: true)
        Self.logger.warning("Event tap was disabled (\(timedOut ? "timeout" : "user input", privacy: .public)) and re-enabled")
    }

    /// macOS disabled the auxiliary tap (timeout or secure input). Only the menu is dropped, with
    /// everything it swallowed; the tap goes away right after. The main tap and its stroke state
    /// are not involved.
    func recoverFromDisabledMenuTap(timedOut: Bool) {
        presentMenu(menu.cancel())
        Task { [weak self] in self?.removeMenuTapIfIdle() }
        Self.logger.warning("Menu event tap was disabled (\(timedOut ? "timeout" : "user input", privacy: .public)) and removed")
    }
}

/// C callback of the event tap. Runs on the main thread because the run-loop source is only
/// added to the main run loop.
private func gestureEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<MacGestureEventTap>.fromOpaque(refcon).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        let timedOut = type == .tapDisabledByTimeout
        MainActor.assumeIsolated { tap.recoverFromDisabledTap(timedOut: timedOut) }
        return Unmanaged.passUnretained(event)
    }
    if CGEventBridge.isSynthetic(event) {
        return Unmanaged.passUnretained(event)
    }
    if type == .keyDown || type == .keyUp || type == .flagsChanged {
        // Key and modifier events reach the tap only for a key or modifier trigger (issue #281). Plain values
        // cross into the main actor, not the event itself, as for the pointer path below.
        let keyCode = type == .flagsChanged ? 0 : event.getIntegerValueField(.keyboardEventKeycode)
        let isRepeat = type == .keyDown && event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        let flags = event.flags
        let location = event.location
        let timestamp = event.timestamp
        let (outcome, trigger) = MainActor.assumeIsolated {
            (tap.processKeyEvent(
                type: type,
                keyCode: keyCode,
                flags: flags,
                isRepeat: isRepeat,
                location: location,
                timestamp: timestamp
            ), tap.strokeTrigger)
        }
        if let replayPoint = outcome.replayPoint {
            CGEventBridge.postReplay(for: trigger, at: replayPoint)
        }
        return outcome.drop ? nil : Unmanaged.passUnretained(event)
    }
    // Only other-button events read the button number; flags are one field read (issue #260).
    let buttonNumber = type == .otherMouseDown || type == .otherMouseDragged || type == .otherMouseUp
        ? event.getIntegerValueField(.mouseEventButtonNumber)
        : 0
    guard let input = CGEventBridge.pointerEvent(
        type: type,
        location: event.location,
        timestamp: event.timestamp,
        buttonNumber: buttonNumber,
        flags: event.flags
    ) else {
        return Unmanaged.passUnretained(event)
    }
    // Plain values cross out of the main actor; the replay uses the trigger that produced the stroke.
    let (decision, trigger) = MainActor.assumeIsolated { (tap.process(input), tap.strokeTrigger) }
    switch decision {
    case .passThrough:
        return Unmanaged.passUnretained(event)
    case .suppress, .deliver:
        return nil
    case .replayClick(let point):
        CGEventBridge.postReplay(for: trigger, at: point)
        return nil
    }
}

/// C callback of the auxiliary menu tap (Escape, left and other buttons). Runs on the main thread
/// for the same reason as `gestureEventTapCallback`.
private func menuEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<MacGestureEventTap>.fromOpaque(refcon).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        let timedOut = type == .tapDisabledByTimeout
        MainActor.assumeIsolated { tap.recoverFromDisabledMenuTap(timedOut: timedOut) }
        return Unmanaged.passUnretained(event)
    }
    if CGEventBridge.isSynthetic(event) {
        return Unmanaged.passUnretained(event)
    }
    // Plain values cross into the main actor; the non-Sendable event stays in this callback.
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let flags = event.flags
    let location = event.location
    let timestamp = event.timestamp
    // Same button classification as the main tap, so a press and its release always agree (issue #260).
    let buttonNumber = type == .otherMouseDown || type == .otherMouseDragged || type == .otherMouseUp
        ? event.getIntegerValueField(.mouseEventButtonNumber)
        : 0
    let swallow = MainActor.assumeIsolated {
        tap.processMenuTapEvent(
            type: type, keyCode: keyCode, flags: flags, location: location, timestamp: timestamp, buttonNumber: buttonNumber
        )
    }
    return swallow ? nil : Unmanaged.passUnretained(event)
}

/// Creates and removes the auxiliary menu tap. A seam so the tap lifecycle can be tested without
/// a real event tap. The token returned by `install` is opaque to the caller.
struct MenuTapDriver {
    /// Creates and enables the tap for `mask`; `userInfo` goes to its callback. `nil` if it could not be created.
    let install: @MainActor (_ mask: CGEventMask, _ userInfo: UnsafeMutableRawPointer) -> AnyObject?
    let remove: @MainActor (AnyObject) -> Void

    /// The real tap: a session event tap for the given mask on the main run loop.
    static let system = MenuTapDriver(
        install: { mask, userInfo in
            guard let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: menuEventTapCallback,
                userInfo: userInfo
            ) else { return nil }
            guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
                CFMachPortInvalidate(port)
                return nil
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            return SystemMenuTap(port: port, source: source)
        },
        remove: { token in
            guard let tap = token as? SystemMenuTap else { return }
            CGEvent.tapEnable(tap: tap.port, enable: false)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), tap.source, .commonModes)
            CFMachPortInvalidate(tap.port)
        }
    )
}

/// The Mach port and run-loop source of the system menu tap. Only used on the main actor.
@MainActor
private final class SystemMenuTap {
    let port: CFMachPort
    let source: CFRunLoopSource

    init(port: CFMachPort, source: CFRunLoopSource) {
        self.port = port
        self.source = source
    }
}
