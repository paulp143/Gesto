#if os(Linux)
import Foundation
import Glibc
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// Composition root of the `gesto` daemon (issues #167–#172): wires the evdev source, the dispatcher,
/// the virtual keyboard and the permission handling, then runs until SIGINT or SIGTERM.
///
/// Unlike the spike it does not exit without rights: it reports the problem and waits, event-driven,
/// until the rights appear. The virtual keyboard exists only while gestures run.
@MainActor
public final class DaemonApp {
    private let options: DaemonOptions
    private let log: @Sendable (String) -> Void = { message in
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
    private var signalSources: [any DispatchSourceSignal] = []
    /// Held open for the whole run; the kernel drops the lock when the process ends.
    private var lockDescriptor: Int32 = -1
    private var keyboard: (any KeyStrokeSink)?
    private var reporter: ProblemReporter?
    private var controller: GestureInputController?
    private var dispatcher: GestureActionDispatcher?
    private var switcher: ProfileSwitcher?
    private var sync: SettingsSync?
    private var permissionObserver: (any AccessObserving)?
    private var performer: LinuxShortcutActionPerformer?
    /// Path of the running executable; the profiles and the sibling programs are found relative to it.
    private var executable = ""
    private var session = LinuxSession.unknown
    /// The GTK agent: tray, notifications, HUD and help bar (issue #172). `nil` without one.
    private var agent: (any AgentLink)?
    /// Which page in front blocks the gestures, and when the agent is asked for it (issue #336).
    private var pageGate = PageGate()
    /// The number of the last `page-watch` that was sent; only reports with it are taken.
    private var pageWatchNumber = 0
    /// Runs while the last page question did not go into the agent's socket and is to be sent again.
    private var pageResendTimer: (any LinuxOneShotTimer)?
    private var pageResends = 0
    private static let maximumPageResends = 5
    /// The first pause before sending again; doubled each time.
    private static let pageResendMilliseconds = 100
    /// A stroke is under way, as far as the progress tells. A block that comes during it waits for its end.
    private var isStrokeRunning = false
    /// A dialog of the settings window is in front, so the trigger goes to it (issue #343).
    private var isSettingsDialogActive = false
    /// Counts the recognized gestures, so of several waiting actions only the newest may open a menu.
    private var gestureNumber = 0
    /// What `updateTriggerActivity` last gave to the desktop: `true` if the trigger runs. `nil` before the first time.
    private var triggerIsActive: Bool?
    private var launcher: ProcessLauncher?
    /// Set once the release notes were checked in this daemon run (issue #243).
    private var releaseNotesChecked = false
    private var hud: StrokeHudPresenter?
    private var helpBar: HelpBarPresenter?
    /// Input source, kept to hand it a new tolerance on settings changes (issue #177).
    private var source: (any DaemonInputSource)?
    /// The trigger the user chose, and the one the daemon runs: they differ when the session cannot provide the
    /// chosen one.
    private var wantedTrigger: GestureTrigger = .secondaryButtonDrag
    private var appliedTrigger: GestureTrigger = .secondaryButtonDrag
    /// The key trigger the GNOME extension could not bind. It is not tried again, and not reported again after every
    /// lock of the screen, until the setting changes.
    private var refusedTrigger: GestureTrigger?
    /// Sends HUD, help bar and trail settings to the agent (issue #177).
    private var overlayStyle: OverlayStylePresenter?
    /// Passes the "check for updates" setting on to the agent, which owns the update helper (issue #207).
    private var updateSetting: UpdateSettingPresenter?
    /// Opens the search menu and types into the Files window (issue #230).
    private var searchMenu: SearchMenuCoordinator?
    /// Opens the function menu and sends the chosen shortcut into its source window (issue #318).
    private var functionMenu: FunctionMenuCoordinator?
    /// Tolerance last handed to the source, to log and send only real changes.
    private var appliedRecognizer: RecognizerConfiguration?
    /// Active window, layout, held modifiers and trigger keys of the session; chosen in `run`.
    private var desktop: any DesktopBackend = PlainDesktop()
    /// Who draws in this session and whether it can; chosen in `run`.
    private var router = OverlayRouter(drawing: .agent)
    private var currentLayout: LinuxKeyboardLayout?
    /// Every loaded profile (the user's folder and the bundled one), switchable in the settings (issue #74).
    private var profileBases: [BundledProfileBase] = []

    /// The devices, or what stands in for them.
    private let io: DaemonIO
    /// The environment of the process; tests give their own.
    private let environment: [String: String]

    public convenience init(options: DaemonOptions) {
        self.init(options: options, io: .system)
    }

    package init(
        options: DaemonOptions, io: DaemonIO,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.options = options
        self.io = io
        self.environment = environment
    }

    /// Never returns: ends with `exit` or when the dead-man timer kills the process.
    public func run() -> Never {
        if options.timeoutSeconds > 0 {
            // SIGALRM's default action ends the process; the kernel then releases every grab and
            // destroys the virtual devices, so a hung daemon can never leave the mouse dead. A process
            // stopped by SIGSTOP (which cannot be ignored) only dies once it is continued; Ctrl+Z is
            // handled below, and `kill -9` from SSH always works.
            _ = alarm(options.timeoutSeconds)
            log("dead-man timer: \(options.timeoutSeconds) s")
        }
        acquireSingleInstanceLock()
        start()
        installSignalHandlers()
        dispatchMain()
    }

    /// Everything `run` does between the lock and waiting for events. Returns, so that tests can drive the daemon.
    func start() {
        let log = self.log
        executable = Self.executablePath()
        session = LinuxSession(environment: environment)
        renewGnomeExtension()
        desktop = io.makeDesktop(
            session, log, options.printsActiveApp, environment,
            { [unowned self] in self.switcher?.catalog.profile(forBundleIdentifier: $0) != nil }
        )
        router = OverlayRouter(drawing: Self.drawingTarget(for: session))
        launcher = ProcessLauncher(log: log)
        // A problem goes to the log and, if an agent runs, to a desktop notification and the tray.
        let reporter = ProblemReporter { [unowned self] problem in
            let body = problem.body(executablePath: self.executable)
            log("problem: \(problem.title). \(body)")
            self.send(.problem(title: problem.title, body: body))
            self.sendTrayState()
        }
        self.reporter = reporter

        let performer = LinuxShortcutActionPerformer(
            send: { [unowned self] stroke in self.keyboard?.send(stroke) ?? false },
            openGestoSettings: { [unowned self] in self.launchSettings() },
            onSendFailure: { reporter.report(.keyboardWriteFailed) },
            log: { log($0) }
        )
        self.performer = performer
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: LinuxActionMap.defaults), performer: performer)
        self.dispatcher = dispatcher
        let hud = StrokeHudPresenter(
            send: { [unowned self] in self.send($0) },
            label: { LinuxActionPresentation.feedbackLabel(for: dispatcher.preview($0)) }
        )
        let helpBar = HelpBarPresenter(send: { [unowned self] in self.send($0) })
        hud.helpBar = helpBar
        self.hud = hud
        self.helpBar = helpBar
        self.overlayStyle = OverlayStylePresenter(send: { [unowned self] in self.send($0) })
        self.updateSetting = UpdateSettingPresenter(send: { [unowned self] in self.send($0) })
        let searchMenu = SearchMenuCoordinator(
            send: { [unowned self] in self.send($0) },
            activeWindow: { [unowned self] in self.desktop.activeWindow() },
            type: { [unowned self] strokes in
                guard let keyboard = self.keyboard else { return false }
                for stroke in strokes where !keyboard.send(stroke) { return false }
                return true
            },
            modifiersHeld: { [unowned self] in self.desktop.modifiersHeld($0) },
            timer: TaskOneShotTimer(),
            log: { log($0) }
        )
        self.searchMenu = searchMenu
        let functionMenu = FunctionMenuCoordinator(
            send: { [unowned self] in self.send($0) },
            activeWindow: { [unowned self] in self.desktop.activeWindow() },
            modifiersHeld: { [unowned self] in self.desktop.modifiersHeld($0) },
            perform: { performer.perform(.custom($0)) },
            log: { log($0) }
        )
        self.functionMenu = functionMenu
        let settings: @MainActor () -> GestoSettings = { [unowned self] in self.sync?.settings ?? .default }
        let source = io.makeSource(DaemonIO.SourceArguments(
            configuration: LinuxRecognizerSettings.configuration(for: .default, overrideCounts: options.segmentLength),
            grabsDevices: options.grabsDevices,
            // Progress costs one hop to the main actor per new direction; only worth it if something draws it.
            reportsProgress: Self.reportsProgress(for: session, startsAgent: options.startsAgent),
            modifierProbeKind: Self.modifierProbeKind(for: session),
            log: log,
            onStrokeProgress: { [unowned self] progress in
                if progress == .pressed {
                    self.isStrokeRunning = true
                    searchMenu.strokePressed()
                    functionMenu.strokePressed()
                    // Waiting actions stay waiting: a modifier of the trigger is still held (issue #282).
                    self.desktop.strokePressed()
                }
                hud.handle(progress)
            },
            onStrokeEnd: { [unowned self] end in
                hud.strokeEnded(end)
                if self.isStrokeRunning {
                    // A block that came during the stroke comes into force now.
                    self.isStrokeRunning = false
                    self.updateTriggerActivity()
                }
                switch end {
                case .gesture(let gesture):
                    // A trigger with modifiers waits until they are up, so the shortcut of the action does not merge with them.
                    self.gestureNumber += 1
                    let number = self.gestureNumber
                    self.runWhenTriggerModifiersReleased {
                        let resolution = dispatcher.dispatch(gesture)
                        // Gestures and resolutions only; coordinates never reach the log.
                        log("\(gesture) -> \(resolution)")
                        // Of several actions that waited, only the last may open a menu: the keys of the ones
                        // after it would go into the menu.
                        guard number == self.gestureNumber else { return }
                        if resolution.opensSearchMenu { searchMenu.requestOpen(settings()) }
                        if resolution.opensFunctionMenu { functionMenu.requestOpen(profile: self.switcher?.activeProfile) }
                    }
                case .replayTriggerKey:
                    self.replayTriggerKey()
                    dispatcher.cancelPendingConfirmation()
                case .withoutGesture:
                    dispatcher.cancelPendingConfirmation()
                }
                // A backend whose wait for the release the press ended waits again, also after no gesture.
                self.desktop.strokeEnded()
            },
            // One hop per coalesced trail tick (at most ~60 a second, only while a stroke is visible).
            onTrailTick: { hud.trailMoved() },
            // The page may have changed without an event; asked again, at most once per press, no polling.
            onBlockedPress: { [unowned self] in self.applyGate(self.pageGate.recheck()) }
        ))
        source.onReaderStopped = { reporter.report(.readerStopped) }
        self.source = source

        let permissionObserver = io.makeAccessObserver(log)
        self.permissionObserver = permissionObserver
        let permission = LinuxInputPermission(
            probe: io.permission,
            observe: { permissionObserver.observe($0) },
            stopObserving: { permissionObserver.stop() },
            showAdvice: { reporter.report(.inputAccessMissing($0)) },
            openSettings: { [unowned self] in self.launchSettings() }
        )
        let controller = GestureInputController(source: source, permission: permission)
        controller.onStatusChange = { [unowned self] status in
            log("status: \(status)")
            // A pause must give the trigger key back to the apps (issue #282), and so must a blocked page.
            if status != .running { self.isStrokeRunning = false }
            // A pause ends the watch and keeps the verdict; the resume asks again.
            self.applyGate(self.pageGate.running(status == .running))
            self.updateTriggerActivity()
            if status == .running {
                reporter.resolveInputAccess()
                self.openKeyboard()
            } else {
                self.searchMenu?.stop()
                self.functionMenu?.stop()
                self.closeKeyboard()
                // A stroke that was under way ends with no further word of the reader: the HUD and the line go now.
                hud.strokeEnded(.withoutGesture)
            }
            self.sendTrayState()
        }
        self.controller = controller

        startSettingsAndProfiles(dispatcher: dispatcher)
        startActiveApp()
        startAgent()

        log("Release all mouse buttons. Press Ctrl+C to stop.")
        controller.activate()
    }

    // MARK: Lifecycle

    /// Keeps an installed copy of the Shell extension at the version of this daemon; the shell loads it at the next
    /// login. It installs nothing the user did not install.
    private func renewGnomeExtension() {
        guard session == .gnomeWayland else { return }
        do {
            if try GnomeExtensionInstaller(environment: environment, executablePath: executable).renewIfOutdated() {
                log("updated the GNOME Shell extension; it takes effect after the next login")
            }
        } catch {
            log("cannot update the GNOME Shell extension: \(error)")
        }
    }

    /// One daemon per user session: a second start exits quietly.
    private func acquireSingleInstanceLock() {
        guard let path = LinuxPaths.runtimeLockFile(environment: environment) else {
            log("neither XDG_RUNTIME_DIR nor HOME is an absolute path; cannot run")
            exit(1)
        }
        let directory = (path as NSString).deletingLastPathComponent
        // With XDG_RUNTIME_DIR unset the lock lives in ~/.config/gesto, which a fresh account lacks.
        guard LinuxSettingsFile.ensureDirectory(directory) else {
            log("cannot create \(directory)")
            exit(1)
        }
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            log("cannot open \(path)")
            exit(1)
        }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            log("Gesto is already running.")
            exit(0)
        }
        lockDescriptor = descriptor
    }

    // MARK: Settings and profiles

    /// Loads the profiles once, starts following the settings file and applies the current settings.
    /// Mirrors the macOS start (`AppDelegate.startProfiles`): the user's global bindings are what every
    /// profile is overlaid on, and the profile of the frontmost app replaces the dispatcher's bindings.
    private func startSettingsAndProfiles(dispatcher: GestureActionDispatcher) {
        guard let configDirectory = LinuxPaths.configDirectory(environment: environment),
              let userProfiles = LinuxPaths.userProfilesDirectory(environment: environment) else {
            log("neither XDG_CONFIG_HOME nor HOME is an absolute path; cannot run")
            exit(1)
        }
        let log = self.log
        let sync = SettingsSync(file: LinuxSettingsFile(directory: configDirectory), log: log) { [unowned self] settings in
            self.apply(settings)
        }
        self.sync = sync

        let dataDirectory = LinuxPaths.dataDirectory(environment: environment, executablePath: executable)
        // The user's folder first: `ProfileCatalog.load` keeps the first profile per identifier.
        let storage = DirectoryProfileStorage(directories: [userProfiles, dataDirectory + "/profiles"])
        let result = ProfileCatalog.load(storage.loadProfileFiles(), global: LinuxActionMap.defaults)
        for error in result.errors { log("profile: \(error.description)") }
        log("Loaded \(result.catalog.profiles.count) profiles")
        profileBases = result.catalog.profiles.map { BundledProfileBase($0) }

        let settings = sync.settings
        let switcher = ProfileSwitcher(catalog: catalog(for: settings), dispatcher: dispatcher)
        switcher.activate(bundleIdentifier: nil)
        self.switcher = switcher
        apply(settings)
        sync.start()
    }

    // MARK: Agent and settings window

    /// Starts the GTK agent next to this executable. Without it (not installed, `--no-agent`) the daemon
    /// runs on: problems then only reach the log.
    private func startAgent() {
        guard options.startsAgent else { return }
        let agent = io.makeAgent(DaemonIO.AgentArguments(
            executablePath: LinuxPaths.sibling("gesto-agent", ofExecutable: executable),
            enablesHUD: session.supportsOverlay,
            log: log,
            onMessage: { [unowned self] in self.handleReply($0) }
        ))
        // What the agent knew goes with it: nothing stays blocked, and the restarted one is asked again at `ready`.
        agent.onEnded = { [unowned self] in
            self.applyGate(self.pageGate.agentGone())
            // The next agent is asked anew.
            self.cancelPageResend()
        }
        guard agent.start() else {
            log("the agent is not available; there is no tray, HUD or notification")
            return
        }
        self.agent = agent
    }

    /// The one way out for the messages: the router decides whether the agent or the shell gets them.
    private func send(_ message: DaemonToAgent) {
        switch router.target(for: message) {
        case .agent: _ = agent?.send(message)
        case .shell: desktop.sendOverlay(message)
        }
    }

    /// Whether something draws the HUD and the trail of a stroke: the agent, or the Shell extension. Under GNOME
    /// Wayland the press ends the extension's wait for a release (issue #282), so it is reported there without an agent too.
    static func reportsProgress(for session: LinuxSession, startsAgent: Bool) -> Bool {
        session == .gnomeWayland || session.supportsOverlay && startsAgent
    }

    /// Where the reader asks for the modifiers of a button trigger: the X server, the Shell extension, or nowhere.
    static func modifierProbeKind(for session: LinuxSession) -> ModifierProbeKind {
        switch session {
        case .x11, .unknown: .x11
        case .gnomeWayland: .shell
        case .wayland: .none
        }
    }

    /// Who draws: the agent under X11, the Shell extension under GNOME Wayland. Without an overlay it is the agent
    /// as well, which reports that it cannot.
    private static func drawingTarget(for session: LinuxSession) -> OverlayRouter.Target {
        switch session {
        case .x11, .wayland, .unknown: .agent
        case .gnomeWayland: .shell
        }
    }

    /// The agent or the shell said what it can draw; only the drawing target of the session counts.
    private func overlayReady(_ readiness: OverlayRouter.Readiness, from target: OverlayRouter.Target) {
        let needsStyle = router.setReadiness(readiness, for: target)
        let drawing = router.drawing
        hud?.isEnabled = drawing.hud
        hud?.isTrailEnabled = drawing.hud && drawing.trail
        helpBar?.isEnabled = drawing.menus
        searchMenu?.isEnabled = drawing.menus
        functionMenu?.isEnabled = drawing.menus
        overlayStyle?.isEnabled = drawing.hud
        if needsStyle { overlayStyle?.agentReady() }
    }

    /// Answers of the agent, and of the shell where it draws.
    private func handleReply(_ message: AgentToDaemon) {
        switch message {
        case .ready(let canDrawOverlay, let canDrawTrail):
            // Sent again by a restarted agent, so everything it needs to know is repeated.
            overlayReady(OverlayRouter.Readiness(hud: canDrawOverlay, trail: canDrawTrail), from: .agent)
            updateSetting?.agentReady()
            sendTrayState()
            for problem in reporter?.active ?? [] {
                send(.problem(title: problem.title, body: problem.body(executablePath: executable)))
            }
            checkReleaseNotesOnce()
            // The agent knows nothing of the watch, also after a restart.
            applyGate(pageGate.agentRestarted())
        case .openSettings:
            launchSettings()
        case .togglePause:
            sync?.update { $0.gesturesEnabled.toggle() }
        case .quit:
            shutdown()
        case .searchFiles(let query):
            searchMenu?.filesRequested(query: query)
        case .functionMenuChoose(let id, let index):
            functionMenu?.chosen(menuID: id, index: index)
        case .filesLaunchFailed:
            searchMenu?.filesLaunchFailed()
        case .page(let number, let host, let path):
            // Host and path pass through here and nowhere else: never logged, never stored. Only the answers to the
            // last question count: an older one may belong to another window.
            guard number == pageWatchNumber else { return }
            applyGate(pageGate.page(ActivePage(host: host, path: path)))
        case .pageNone(let number):
            guard number == pageWatchNumber else { return }
            applyGate(pageGate.page(nil))
        }
    }

    /// Paused wins: while the user has paused gestures no problem matters (nothing runs), and the menu must
    /// offer to resume. Otherwise a problem asks for attention, else the icon shows that gestures run.
    private func sendTrayState() {
        guard agent != nil else { return }
        if controller?.status == .paused {
            send(.tray(.paused))
        } else if let problem = reporter?.active.first {
            send(.tray(.attention(problem.title)))
        } else {
            send(.tray(.running))
        }
    }

    /// Release notes after an update (issue #243): checked once per daemon run, when the agent is ready and a display
    /// exists. Reads only the version and state files; gesto-settings parses the notes.
    private func checkReleaseNotesOnce() {
        guard !releaseNotesChecked else { return }
        releaseNotesChecked = true
        guard let configDirectory = LinuxPaths.configDirectory(environment: environment),
              let statePath = LinuxPaths.releaseNotesStateFile(environment: environment) else { return }
        let versionText = LinuxPaths.versionFile(executablePath: executable)
            .flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }
        // Heuristic for "Gesto ran before": a settings file or an autostart entry. A user who never changed a setting
        // and never enabled autostart counts as a first install and sees no notes (documented in releasing.md).
        let prior = [LinuxSettingsFile(directory: configDirectory).path, LinuxPaths.autostartFile(environment: environment)]
            .compactMap { $0 }
        guard let selection = ReleaseNotesStartupCheck.selection(
            versionFileText: versionText,
            store: ReleaseNotesStateFile(path: statePath),
            priorInstallationPaths: prior
        ) else { return }
        launcher?.launchDetached(
            LinuxPaths.sibling("gesto-settings", ofExecutable: executable),
            arguments: LinuxReleaseNotesLaunch.arguments(for: selection)
        )
    }

    private func launchSettings() {
        launcher?.launchDetached(LinuxPaths.sibling("gesto-settings", ofExecutable: executable), arguments: [])
    }

    // MARK: Active app and layout

    /// The desktop of the session: X11 has an active window and trigger keys, GNOME Wayland an active window through
    /// the Shell extension, everything else nothing.
    static func makeDesktop(
        for session: LinuxSession, log: @escaping @Sendable (String) -> Void, dumpsWMClass: Bool,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        hasProfile: @escaping @MainActor (String) -> Bool = { _ in false }
    ) -> any DesktopBackend {
        switch session {
        case .x11:
            X11Desktop(log: log, dumpsWMClass: dumpsWMClass)
        case .gnomeWayland:
            GnomeDesktop(environment: environment, log: log, dumpsIdentifiers: dumpsWMClass, hasProfile: hasProfile)
        case .wayland, .unknown:
            PlainDesktop()
        }
    }

    /// Follows the active window under X11 and GNOME Wayland, so the profile of that app applies. Everywhere else the
    /// global bindings apply for good. Also resolves the keyboard layout for the shortcuts.
    private func startActiveApp() {
        log("session: \(session)")
        if options.printsActiveApp, !session.supportsActiveApp {
            log("--print-active-app needs an X11 or GNOME Wayland session")
        }
        desktop.start(DesktopEvents(
            appChanged: { [unowned self] in self.appChanged($0) },
            windowChanged: { [unowned self] in
                self.searchMenu?.activeWindowChanged($0)
                self.settingsDialogChanged(with: $0)
                self.applyGate(self.pageGate.focusChanged(app: $0.appIdentifier))
            },
            layoutChanged: { [unowned self] in self.updateKeyboardLayout() },
            keyInput: { [unowned self] in self.source?.sendKeyInput($0) },
            capabilitiesChanged: { [unowned self] in self.applyTrigger(self.wantedTrigger) },
            triggerUnavailable: { [unowned self] in
                // A key that another program holds: the right-button drag runs until the setting changes.
                self.reporter?.report(.triggerUnavailable)
                if self.session == .gnomeWayland { self.refusedTrigger = self.wantedTrigger }
                self.useTrigger(.secondaryButtonDrag)
            },
            probeChanged: { [unowned self] descriptor in
                if let source = self.source {
                    source.setShellProbe(descriptor)
                } else if let descriptor {
                    _ = Glibc.close(descriptor)
                }
            },
            keyStrokeCancelled: { [unowned self] in self.source?.cancelKeyStroke() },
            sessionEnded: { [unowned self] in self.shutdown() },
            overlayReply: { [unowned self] in self.handleReply($0) },
            overlayReadinessChanged: { [unowned self] in self.overlayReady($0, from: .shell) }
        ))
        applyTrigger(wantedTrigger)
        updateKeyboardLayout()
    }

    /// The change does not tell a dialog from a window under X11 (`X11DesktopObserver`), so for the settings app
    /// alone the window is read once more.
    private func settingsDialogChanged(with window: ActiveWindow) {
        let isDialog = SettingsDialogRule.isSettingsApp(window.appIdentifier)
            && SettingsDialogRule.blocksGestures(desktop.activeWindow())
        setSettingsDialogActive(isDialog)
    }

    private func setSettingsDialogActive(_ isActive: Bool) {
        guard isActive != isSettingsDialogActive else { return }
        isSettingsDialogActive = isActive
        updateTriggerActivity()
    }

    private func appChanged(_ identifier: String?) {
        // Without an active window there is no window change, so the block would stay.
        if !SettingsDialogRule.isSettingsApp(identifier) { setSettingsDialogActive(false) }
        applyGate(pageGate.focusChanged(app: identifier))
        searchMenu?.appSwitched()
        functionMenu?.appSwitched()
        dispatcher?.cancelPendingConfirmation()
        switcher?.activate(bundleIdentifier: identifier)
        if let switcher {
            helpBar?.appActivated(
                identifier,
                status: controller?.status ?? .inactive,
                settings: sync?.settings ?? .default,
                catalog: switcher.catalog
            )
        }
        if options.printsActiveApp {
            let profile = switcher?.activeProfile?.bundleIdentifier
            log("profile: \(profile ?? "global bindings")")
        }
    }

    /// Chooses the trigger the user set, or the right-button drag when the session cannot provide it (issue #282).
    private func applyTrigger(_ wanted: GestureTrigger) {
        wantedTrigger = wanted
        guard wanted != refusedTrigger else {
            useTrigger(.secondaryButtonDrag)
            return
        }
        refusedTrigger = nil
        let effective = LinuxTriggerMapping.effective(
            wanted, availability: desktop.triggerAvailability, session: session
        )
        reporter?.triggerApplied(effective, wanted: wanted)
        useTrigger(effective.trigger)
    }

    /// Does what the page gate says: asks the agent for the page, or lets the page's block take effect.
    private func applyGate(_ actions: [PageGate.Action]) {
        for action in actions {
            switch action {
            case .watch(let isOn):
                // A new number for every question, also for "stop": a late answer is then no answer.
                pageWatchNumber += 1
                sendPageQuestion(.pageWatch(enabled: isOn, number: pageWatchNumber))
            case .recheck:
                pageWatchNumber += 1
                sendPageQuestion(.pageRecheck(number: pageWatchNumber))
            case .blocked(let isBlocked):
                // Only with the test switch of the page watch: the verdict alone, never an address.
                if environment["GESTO_PAGE_DIAGNOSTICS"] != nil {
                    let milliseconds = DispatchTime.now().uptimeNanoseconds / 1_000_000
                    log("page-diagnostic t=\(milliseconds) blocked=\(isBlocked ? "yes" : "no")")
                }
                updateTriggerActivity()
            }
        }
    }

    /// Sends a `page-watch` or `page-recheck`. Only the newest one counts, so it replaces one that waits.
    private func sendPageQuestion(_ message: DaemonToAgent) {
        cancelPageResend()
        deliverPageQuestion(message)
    }

    /// A full socket must not lose it: without "stop" the agent would go on reading pages, and the reports to a lost
    /// question carry an older number and count for nothing. Sent again a few times, then left.
    private func deliverPageQuestion(_ message: DaemonToAgent) {
        guard let agent, !agent.send(message) else { return }
        guard pageResends < Self.maximumPageResends else {
            log("the agent does not take the page watch")
            return
        }
        let timer = io.makeTimer()
        pageResendTimer = timer
        timer.schedule(afterMilliseconds: Self.pageResendMilliseconds << pageResends) { [weak self] in
            self?.deliverPageQuestion(message)
        }
        pageResends += 1
    }

    private func cancelPageResend() {
        pageResendTimer?.cancel()
        pageResendTimer = nil
        pageResends = 0
    }

    /// The one place that decides whether the trigger works: gestures run, the page in front is not blocked and no
    /// dialog of the settings is in front.
    /// A pause or a blocked page gives the trigger key back to the apps and lets a press of the mouse button
    /// through. A block that arrives during a stroke waits for its end, so the stroke is not cancelled. Called
    /// whenever one of the two changes; the desktop is told only when the answer changes.
    private func updateTriggerActivity() {
        let isBlocked = (pageGate.isBlocked || isSettingsDialogActive) && !isStrokeRunning
        source?.setGesturesBlocked(isBlocked)
        let isActive = controller?.status == .running && !isBlocked
        guard isActive != triggerIsActive else { return }
        triggerIsActive = isActive
        if isActive { desktop.resumeTrigger() } else { desktop.suspendTrigger() }
    }

    /// Hands a trigger to the reader, the trigger keys and the stroke bookkeeping.
    private func useTrigger(_ trigger: GestureTrigger) {
        appliedTrigger = trigger
        source?.setTrigger(trigger)
        desktop.useTrigger(trigger)
    }

    /// Runs `action` now, or once the modifiers of the applied trigger are up (issue #282).
    private func runWhenTriggerModifiersReleased(_ action: @escaping @MainActor () -> Void) {
        guard !appliedTrigger.modifiers.isEmpty else {
            action()
            return
        }
        desktop.whenReleased(appliedTrigger.modifiers, action)
    }

    /// Plays the trigger key as a press through the virtual keyboard (issue #282). Only a key trigger replays.
    private func replayTriggerKey() {
        guard case .key(let key) = appliedTrigger.input, !desktop.replayTriggerKey(), let keyboard else { return }
        _ = keyboard.send(LinuxKeyStroke(key: key.code, modifiers: Self.strokeModifiers(appliedTrigger.modifiers)))
    }

    /// The left-hand modifier keys of a trigger's modifier set, for the virtual keyboard.
    static func strokeModifiers(_ modifiers: PointerModifiers) -> [UInt16] {
        var codes: [UInt16] = []
        if modifiers.contains(.control) { codes.append(LinuxKeyCode.leftCtrl) }
        if modifiers.contains(.shift) { codes.append(LinuxKeyCode.leftShift) }
        if modifiers.contains(.option) { codes.append(LinuxKeyCode.leftAlt) }
        if modifiers.contains(.command) { codes.append(LinuxKeyCode.leftMeta) }
        return codes
    }

    /// Override > the layout the desktop reports (the first of the X server, the active one of GNOME Shell) > system
    /// default.
    private func updateKeyboardLayout() {
        let layout: LinuxKeyboardLayout
        if let desktopLayout = desktop.keyboardLayout() {
            searchMenu?.textLayout = XKBLayoutNames.textLayout(
                override: environment["GESTO_KEYBOARD_LAYOUT"],
                x11Layouts: desktopLayout.names,
                x11Variant: desktopLayout.variant
            )
            layout = XKBLayoutNames.resolve(
                override: environment["GESTO_KEYBOARD_LAYOUT"],
                x11Layout: desktopLayout.names.first,
                systemDefault: StaticKeyboardLayout.systemDefaultLayoutName()
            )
        } else {
            searchMenu?.textLayout = nil
            layout = StaticKeyboardLayout.resolve(environment: environment)
        }
        guard layout != currentLayout else { return }
        currentLayout = layout
        performer?.layout = layout
        log("keyboard layout: \(layout)")
    }

    private func catalog(for settings: GestoSettings) -> ProfileCatalog {
        settings.profileCatalog(global: settings.globalBindings(defaults: LinuxActionMap.defaults), bundled: profileBases, browserTemplate: .linux)
    }

    /// Applies the settings at launch and on every change of the file. Cheap and never per gesture.
    private func apply(_ settings: GestoSettings) {
        controller?.isEnabled = settings.gesturesEnabled
        applyGate(pageGate.configure(settings))
        applyTrigger(settings.gestureTrigger)
        dispatcher?.apply(settings)
        applyOverlayAndTolerance(settings)
        guard let switcher else { return }
        let next = catalog(for: settings)
        if next != switcher.catalog { switcher.replaceCatalog(next) }
    }

    /// Hands the tolerance to the evdev reader and the overlay style to the agent (issue #177). Both only
    /// change when the setting changed, so this costs nothing while the mouse moves.
    private func applyOverlayAndTolerance(_ settings: GestoSettings) {
        let recognizer = LinuxRecognizerSettings.configuration(for: settings, overrideCounts: options.segmentLength)
        if recognizer != appliedRecognizer {
            appliedRecognizer = recognizer
            log("segment length: \(recognizer.minimumSegmentLength) counts (\(options.segmentLength == nil ? "settings" : "--segment-length"))")
        }
        // Always handed over: the source skips an unchanged value itself and sends a value again whose last
        // write did not go through (a full pipe), which a check here would prevent.
        source?.setRecognizerConfiguration(recognizer)
        overlayStyle?.apply(settings)
        updateSetting?.apply(settings)
    }

    /// Path of the running executable; the profiles and sibling programs are found relative to it.
    static func executablePath() -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX) + 1)
        let length = readlink("/proc/self/exe", &buffer, buffer.count - 1)
        guard length > 0 else { return CommandLine.arguments[0] }
        return String(decoding: buffer[0..<length].map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    // MARK: Keyboard

    private func openKeyboard() {
        guard keyboard == nil else { return }
        do {
            keyboard = try io.makeKeyboard()
            reporter?.resolve(.keyboardUnavailable)
        } catch {
            log("cannot create the virtual keyboard: \(error)")
            reporter?.report(.keyboardUnavailable)
        }
    }

    private func closeKeyboard() {
        keyboard?.close()
        keyboard = nil
    }

    private func installSignalHandlers() {
        // Ctrl+Z (also the undo gesture ↑← in a focused terminal) would freeze the process while the
        // mouse is grabbed. Ignored, the process keeps serving the mouse; so do background reads and writes.
        for number in [SIGTSTP, SIGTTIN, SIGTTOU] { signal(number, SIG_IGN) }

        for number in [SIGINT, SIGTERM] {
            signal(number, SIG_IGN)
            let signalSource = DispatchSource.makeSignalSource(signal: number, queue: .main)
            signalSource.setEventHandler { [weak self] in
                Task { @MainActor in self?.shutdown() }
            }
            signalSource.resume()
            signalSources.append(signalSource)
        }
    }

    private func shutdown() -> Never {
        stop()
        exit(0)
    }

    /// Gives back everything `start` opened.
    func stop() {
        controller?.deactivate()
        permissionObserver?.stop()
        cancelPageResend()
        agent?.stop()
        desktop.stop()
        sync?.stop()
        closeKeyboard()
    }
}
#endif
