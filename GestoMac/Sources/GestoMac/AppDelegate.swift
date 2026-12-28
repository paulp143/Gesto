import AppKit
import GestoCore
import UserNotifications
import os

/// Owns the system-wide gesture input for the app's lifetime.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    nonisolated private static let logger = Logger(subsystem: "com.gesto.app", category: "gesture")
    private static let profileLogger = Logger(subsystem: "com.gesto.app", category: "profile")
    private static let menuLogger = Logger(subsystem: "com.gesto.app", category: "menu")

    /// Copies settings from the old bundle identifier once (issue #125). Declared first: property
    /// initializers run in order, so this finishes before the settings below are read.
    /// Keep it above `settingsModel`.
    private let legacyDefaultsMigration: Void = { LegacyDefaultsMigration.run() }()

    /// Observed by the menu. Created with the delegate so it exists before the scene renders.
    let statusModel = GestureStatusModel()
    /// Persisted user settings (issue #49). Loaded once; changes apply immediately.
    let settingsModel = SettingsModel(store: SettingsStore(storage: UserDefaultsSettingsStorage()))
    /// Launch at login (issue #50). Reads the system state only when the settings window opens
    /// or the app becomes active.
    let launchAtLogin = LaunchAtLoginModel(service: SMAppServiceLoginItem())
    /// Opt-in update check (issue #133). Lazy because it reads `settingsModel`. With the setting off
    /// it never makes a request.
    lazy var updateCheck = UpdateCheckModel.live(settings: settingsModel, infoDictionary: Bundle.main.infoDictionary)
    /// Global bindings (issue #52): base of every profile, shown in the gestures tab.
    private let actionMap = ActionMap.globalDefaults
    #if DEBUG
    /// Debug-only fixture recording (issue #8). Created with the delegate so the menu can bind before launch.
    let strokeRecording = StrokeRecordingController()
    /// Debug-only site detection measurements and the `AXManualAccessibility` switch (manual test #114).
    let siteDiagnostics = SiteDetectionDiagnostics()
    #endif
    /// The drawing field of the gesture dialog; the event tap asks it on every trigger press.
    private let gestureDialog = GestureDialogPresence()
    /// The Wrapped window, shared by the coordinator and the Debug preview (issue #217).
    private lazy var wrappedWindow: WrappedWindowController = {
        let controller = WrappedWindowController(factory: AppKitWrappedWindowFactory())
        controller.onWindowPresenceChange = { [weak self] _ in self?.updateRegularAppPresence() }
        return controller
    }()
    /// The menu entry of the Wrapped. Owned here so the menu can observe it from launch (issue #217).
    let wrappedMenu = WrappedMenuModel()
    /// The language preference this run started with. The language section shows a restart hint when the stored
    /// choice differs from it (issue #262).
    private let launchLanguagePreference = MacLanguage.storedPreference()
    /// The write end of the relaunch helper's pipe. Kept open until Gesto ends, so the helper sees the end of file
    /// only then (issue #262).
    private var relaunchLifeline: FileHandle?
    /// Delivers the Wrapped notifications and their clicks (issue #219).
    private let wrappedNotifier = UserNotificationCenterAdapter()
    /// Created together with the usage tracking; `nil` when the statistics folder is unavailable.
    private var wrappedCoordinator: WrappedCoordinator?
    /// Release notes window after an update and from "Neuerungen" in the About tab (issue #242). Created
    /// on demand; the notes file is read only when the window opens.
    private lazy var releaseNotes = ReleaseNotesController(
        factory: AppKitReleaseNotesWindowFactory(),
        loadNotes: { ReleaseNotesBundleFile.load() }
    )
    /// Gesto's settings window. Lazy so the factory can reference the models and `self`. The
    /// window itself is created only when the user opens it and released when it closes.
    private lazy var settingsWindow = SettingsWindowController(factory: AppKitSettingsWindowFactory(
        dependencies: SettingsDependencies(
            status: statusModel,
            settings: settingsModel,
            gestureTrigger: gestureTriggerModel,
            language: languageSettings,
            launchAtLogin: launchAtLogin,
            actionMap: actionMap,
            openAccessibilitySettings: { [weak self] in self?.openAccessibilitySettings() },
            launcherIcons: launcherIcons,
            applicationPicker: appMenuPicker,
            gestureCapture: gestureCapture,
            gestureDialog: gestureDialog,
            profileApplicationPicker: OpenPanelApplicationPicker(message: AppProfilesSettingsModel.pickerMessage),
            bundledProfiles: { [weak self] in self?.bundledProfiles ?? [] },
            startTutorial: { [weak self] in self?.startTutorial() },
            blockedApplicationPicker: OpenPanelApplicationPicker(message: BlockedSettingsModel.pickerMessage),
            currentSiteHost: { [weak self] in self?.manualSiteReader.currentHost() },
            ownBundleIdentifier: ownBundleIdentifier,
            updateCheck: updateCheck,
            statistics: statisticsSettings,
            appVersion: AppVersion.details(in: Bundle.main.infoDictionary),
            openURL: { _ = NSWorkspace.shared.open($0) },
            showReleaseNotes: { [weak self] in self?.showReleaseNotes() }
        )
    ))
    /// The language section of the General tab (issue #262).
    private lazy var languageSettings = LanguageSettingsModel(
        settings: settingsModel,
        launchPreference: launchLanguagePreference,
        restart: { [weak self] in try self?.restartForLanguage() }
    )

    /// Starts the relaunch helper, then quits; the helper opens Gesto again once it has ended (issue #262).
    func restartForLanguage() throws {
        relaunchLifeline = try AppRelaunch.launch(AppRelaunch.Arguments(
            processIdentifier: ProcessInfo.processInfo.processIdentifier,
            appURL: Bundle.main.bundleURL
        ))
        AppTermination.terminateFromMainRunLoop()
    }

    /// Delete action and status of the statistics section (issue #215). Deleting before any tracking
    /// has started only confirms; there is nothing to remove then.
    private lazy var statisticsSettings = StatisticsSettingsModel(
        delete: { [weak self] in try await self?.usageTracking?.recorder.deleteAll() },
        onDeleted: { [weak self] in
            Task { @MainActor in await self?.wrappedCoordinator?.statisticsDeleted() }
        }
    )
    /// Whether a site reader may set `AXManualAccessibility`. Debug builds can switch it off for manual test #114.
    private var manualAccessibilityRule: @MainActor (SupportedBrowser) -> Bool {
        #if DEBUG
        let diagnostics = siteDiagnostics
        return { diagnostics.allowsManualAccessibility(for: $0) }
        #else
        return { $0.enablesManualAccessibility }
        #endif
    }
    /// Decides which apps get `AXManualAccessibility` from the selection reader (issue #307).
    private let chromiumAppDetector = ChromiumAppDetector()
    /// Rule for the selection reader: Chromium and Electron apps, and in Debug builds the switch of manual test #114.
    private var selectionManualAccessibilityRule: @MainActor (String?, pid_t) -> Bool {
        let detector = chromiumAppDetector
        #if DEBUG
        let diagnostics = siteDiagnostics
        return { bundleIdentifier, pid in
            diagnostics.isManualAccessibilityEnabled
                && detector.usesChromiumAccessibility(bundleIdentifier: bundleIdentifier, pid: pid)
        }
        #else
        return { bundleIdentifier, pid in detector.usesChromiumAccessibility(bundleIdentifier: bundleIdentifier, pid: pid) }
        #endif
    }
    /// Sets `AXManualAccessibility` on activated Chromium and Electron apps while the search menu can be used (issue #307).
    private lazy var manualAccessibilityActivator = ManualAccessibilityActivator(
        accessibility: MacBrowserAccessibility(),
        isActive: { [weak self] in
            guard let settings = self?.settingsModel.settings else { return false }
            return settings.isActionEnabled(.searchMenu) && !settings.enabledSearchMenuEntries.isEmpty
        },
        enablesManualAccessibility: selectionManualAccessibilityRule
    )

    /// Hands the frontmost app to the activator. Deferred by the caller, so app activation never waits on it.
    private func activateManualAccessibility() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        manualAccessibilityActivator.appDidActivate(bundleIdentifier: app.bundleIdentifier, pid: app.processIdentifier)
    }
    /// Reads the page of the last app other than Gesto for the manual "Aktuelle Seite deaktivieren"
    /// (issue #113). A separate reader: the gate reader follows the frontmost app, which is Gesto
    /// while its settings window is open.
    private lazy var manualSiteReader = BrowserSiteReader(
        accessibility: MacBrowserAccessibility(),
        frontmostApplication: { [weak self] in self?.foregroundApps.lastForeignApplication() },
        enablesManualAccessibility: manualAccessibilityRule
    )
    /// Windows of the live stroke feedback (issue #177: position, trail look). Created on the first
    /// visible stroke only; configured through `applyOverlayAppearance`.
    private let feedbackSurface = AppKitGestureFeedbackSurface()
    /// Live stroke feedback: trail and direction HUD.
    private lazy var gestureFeedback = GestureFeedbackController(
        surface: feedbackSurface,
        timer: TaskOneShotTimer(),
        label: { [weak self] gesture in self?.feedbackLabel(for: gesture) },
        hints: { [weak self] gesture in self?.feedbackHints(for: gesture) ?? [] }
    )
    /// Icons of the app menu (issue #24). Loaded at launch and when the apps change, never per event.
    private let launcherIcons = LauncherIconCache()
    /// Records the gesture of a system function for the settings (issue #25). Attached to the tap at launch.
    private let gestureCapture = GestureCaptureController()
    /// App picker of the app menu, shared by the settings tab and the tutorial (issue #101). Stateless.
    private let appMenuPicker = OpenPanelApplicationPicker()
    /// Onboarding tutorial (issues #96–#101). Its window and model exist only while it is open.
    private lazy var tutorial = TutorialController(
        factory: AppKitTutorialWindowFactory(dependencies: TutorialDependencies(
            settings: settingsModel,
            launcherIcons: launcherIcons,
            applicationPicker: appMenuPicker,
            openSettings: { [weak self] tab in self?.showSettingsWindow(tab: tab) }
        )),
        capture: gestureCapture,
        exercises: { [weak self] in
            guard let self else { return TutorialExercise.basicGestures(back: nil, undo: nil) }
            return self.settingsModel.settings.tutorialBasicExercises(defaults: self.actionMap)
        },
        trigger: { [weak self] in self?.settingsModel.gestureTrigger ?? .secondaryButtonDrag }
    )
    /// Material of the help bar and the app menu (issues #38, #39). Read on every show, never per event.
    private var overlayMaterial: OverlayMaterial {
        OverlayMaterial.resolve(
            enabled: settingsModel.settings.liquidGlassEnabled,
            isSupported: OverlayMaterial.isLiquidGlassSupported
        )
    }
    /// App menu panel. Its window is created when the menu opens for the first time.
    private lazy var menuPanel = AppMenuPanelController(
        surface: AppKitAppMenuPanelSurface(
            icons: launcherIcons,
            material: { [weak self] in self?.overlayMaterial ?? .visualEffect }
        )
    )
    /// Reads the focused field of the frontmost app for the search menu (issue #229).
    private lazy var focusInspector = MacFocusedFieldInspector()
    /// Carries out the search menu entries: web searches in the default browser, Spotlight and Finder (issue #229).
    private lazy var searchLauncher = MacSearchLauncher(
        typer: CGEventTextTyper(),
        focusedField: focusInspector,
        timer: TaskOneShotTimer()
    )
    /// Connects the search menu gesture to the selection, the native menu and the launcher (issue #229).
    private lazy var searchMenuController = SearchMenuController(
        selectedText: FocusedSelectionReader(
            accessibility: MacBrowserAccessibility(),
            enablesManualAccessibility: selectionManualAccessibilityRule
        ),
        entries: { [weak self] in self?.settingsModel.settings.enabledSearchMenuEntries ?? [] },
        open: { [weak self] content, anchor, gesture, choose in
            self?.usageTracking?.searchMenuOpened(by: gesture)
            SearchMenuNativeMenu.present(content, at: anchor, choose: choose)
        },
        launcher: searchLauncher,
        sourceElement: { [weak self] in self?.focusInspector.focusedElement() }
    )

    /// The performer of the gestures. The function menu sends its chosen shortcut through it (issue #318).
    private var actionPerformer: (any GestureActionPerformer)?
    /// Connects the function menu gesture (↓→↓) to the profile, the native menu and the performer (issue #318).
    private lazy var functionMenuController = FunctionMenuController(
        profile: { [weak self] in self?.profileSwitcher?.activeProfile },
        open: { [weak self] content, anchor, gesture, choose in
            self?.usageTracking?.functionMenuOpened(by: gesture)
            FunctionMenuNativeMenu.present(content, at: anchor, choose: choose)
        },
        perform: { [weak self] action in self?.actionPerformer?.perform(action) },
        frontmostApp: { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    )

    /// Window of the help bar (issue #28); its position comes from the settings (issue #177).
    private lazy var helpBarSurface = AppKitHelpBarSurface(
        material: { [weak self] in self?.overlayMaterial ?? .visualEffect }
    )
    /// Help bar (issue #28). Its window is created on the first show; while hidden it has no timer and
    /// no event tap.
    private lazy var helpBar = HelpBarController(
        surface: helpBarSurface,
        timer: TaskOneShotTimer(),
        mouseDownMonitor: helpBarMouseDownMonitor
    )
    /// Mouse-down watch of the help bar; follows the gesture trigger (issue #279).
    private let helpBarMouseDownMonitor = SystemMouseDownMonitor()
    /// The General tab's trigger section: preset picker and recorder (issue #281).
    private lazy var gestureTriggerModel = GestureTriggerSettingsModel(settings: settingsModel)
    /// Starts or activates the app the user clicked in the menu.
    private let appLauncher = WorkspaceAppLauncher()
    /// Launcher for "App aktivieren" gestures (issue #80): a HUD hint instead of a beep when the app is missing.
    private lazy var actionAppLauncher = WorkspaceAppLauncher(onUnavailable: { [weak self] app in
        self?.gestureFeedback.showTransientText(ActionPresentation.appUnavailableHint(app))
    })
    /// The apps the menu and the icon cache currently use, to react only to real changes.
    private var appliedLauncherApps = MenuSlots<LauncherApp>.empty
    /// Profiles shipped in the app bundle, loaded once (issue #73).
    private var bundledProfiles: [ActionProfile] = []
    /// Factory bases of bundled profiles, built once (issue #74).
    private var bundledBases: [BundledProfileBase] = []
    private var eventTap: MacGestureEventTap?
    private var inputController: GestureInputController?
    private var actionDispatcher: GestureActionDispatcher?
    /// Usage statistics (issues #214, #215). `nil` if no Application Support folder is available.
    private var usageTracking: UsageTrackingController?
    /// Selects the profile of the active app (issue #12). Created at launch.
    private var profileSwitcher: ProfileSwitcher?
    /// App activation notifications for the profile switch and the help bar (issue #29).
    private var workspaceActivationObserver: WorkspaceActivationObserver?
    /// Gesto's own bundle identifier, read once. Activating Gesto hides the help bar (issue #29).
    private let ownBundleIdentifier = Bundle.main.bundleIdentifier
    /// Frontmost and last foreign app, from activation events (issues #112, #113).
    private lazy var foregroundApps = ForegroundAppTracker(
        ownBundleIdentifier: ownBundleIdentifier,
        initialBundleIdentifier: NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    )
    private var menuTrackingObserver: (any NSObjectProtocol)?
    private var appActivationObserver: (any NSObjectProtocol)?

    /// Name of the action for the bottom HUD, with a note if its switch is off. `nil` if unbound.
    private func feedbackLabel(for gesture: Gesture) -> String? {
        // While the settings or the tutorial wait for a gesture, the HUD names the capture, not an action.
        if let label = gestureCapture.activeHUDLabel { return label }
        guard let dispatcher = actionDispatcher else { return nil }
        // `preview` shows a pending quit confirmation (issue #77) without performing anything.
        return ActionPresentation.feedbackLabel(for: dispatcher.preview(gesture))
    }

    /// Possible next gestures for the bottom HUD (issue #27): enabled bindings of the active
    /// profile, or of the globals without a profile, that extend `gesture`. Empty while the
    /// settings wait for a gesture to record.
    private func feedbackHints(for gesture: Gesture) -> [String] {
        if gestureCapture.isCapturing { return [] }
        // No continuation hints while a quit waits for its confirmation (issue #77).
        if actionDispatcher?.isAwaitingConfirmation == true { return [] }
        guard let resolver = actionDispatcher?.resolver else { return [] }
        return resolver.continuations(of: gesture, limit: GestureFeedbackController.maximumHints)
            .map(ActionPresentation.hintText(for:))
    }

    /// Coordinates app activation with profile switching, HUD linger dismissal, and the help bar (#29).
    private lazy var activationCoordinator = AppActivationCoordinator(
        ownBundleIdentifier: ownBundleIdentifier,
        helpBar: helpBar,
        gestureFeedback: gestureFeedback,
        status: { [weak self] in self?.statusModel.status ?? .inactive },
        settings: { [weak self] in self?.settingsModel.settings ?? GestoSettings() },
        isMenuOpen: { [weak self] in self?.eventTap?.isMenuOpen ?? false },
        dismissMenu: { [weak self] in
            self?.eventTap?.dismissMenu()
            self?.searchMenuController.cancelPendingOpen()
            self?.functionMenuController.cancelPendingOpen()
        },
        activateProfile: { [weak self] bundleIdentifier in self?.activateProfile(for: bundleIdentifier) },
        catalog: { [weak self] in self?.profileSwitcher?.catalog },
        cancelPendingConfirmation: { [weak self] in self?.actionDispatcher?.cancelPendingConfirmation() }
    )

    /// Shows the effective gestures of `bundleIdentifier` in the help bar. Called on app activation (#29)
    /// and from the Debug menu.
    func showHelpBar(for bundleIdentifier: String?) {
        activationCoordinator.showHelpBar(for: bundleIdentifier)
    }

    /// Manual trigger (Debug status menu): on the next main-actor turn, after the menu closed,
    /// for the frontmost app.
    func showHelpBarForFrontmostApp() {
        Task { @MainActor [weak self] in
            self?.showHelpBar(for: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Set before launch finishes, so a click on a Wrapped notification that started Gesto is delivered.
        UNUserNotificationCenter.current().delegate = wrappedNotifier
        wrappedNotifier.onOpen = { [weak self] identifier in
            Task { @MainActor in
                await self?.wrappedCoordinator?.notificationOpened(identifier: identifier)
            }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Shortcuts for gestures, media keys and Mission Control for the system functions (issue #25),
        // plus Finder activation and Gesto settings (issue #78).
        let performer = RoutingActionPerformer(
            shortcuts: MacShortcutActionPerformer(),
            systemFunctions: MacSystemFunctionPerformer(),
            activateApp: { [weak self] app in self?.actionAppLauncher.launch(app) },
            openGestoSettings: { [weak self] in self?.presentSettingsWindow(tab: nil) }
        )
        actionPerformer = performer
        let dispatcher = GestureActionDispatcher(
            resolver: ActionResolver(bindings: settingsModel.settings.globalBindings(defaults: actionMap)),
            performer: performer
        )
        dispatcher.apply(settingsModel.settings)
        actionDispatcher = dispatcher
        // The HUD shows the quit confirmation until the next stroke or a cancel (issue #77).
        dispatcher.onPendingConfirmationChange = { [weak self] gesture in
            if let gesture {
                self?.gestureFeedback.showPersistentText(ActionPresentation.quitConfirmationPrompt(gesture))
            } else {
                self?.gestureFeedback.hidePersistentText()
            }
        }
        startProfiles(dispatcher: dispatcher)
        appliedLauncherApps = settingsModel.settings.launcherApps
        launcherIcons.update(for: appliedLauncherApps)
        let launcher = appLauncher
        // Reads the frontmost browser's host only on a trigger press in a browser with blocked sites (issue #111).
        let siteReader = BrowserSiteReader(accessibility: MacBrowserAccessibility(), enablesManualAccessibility: manualAccessibilityRule)
        #if DEBUG
        // Times each gate read for manual test #114; records browser, duration and detected only.
        // The browser comes from `NSWorkspace`, the same source the reader uses, so a read is never
        // attributed to another browser or dropped because the activation tracker is stale.
        let siteSource: any ActiveSiteSource = MeasuringSiteSource(
            wrapping: siteReader,
            browser: { NSWorkspace.shared.frontmostApplication?.bundleIdentifier.flatMap(SupportedBrowser.init(rawValue:)) },
            diagnostics: siteDiagnostics
        )
        #else
        let siteSource: any ActiveSiteSource = siteReader
        #endif
        // Position, trail look and tolerance from the settings (issue #177). The tap starts with the same
        // tolerance, so `appliedRecognizer` is already right when later changes arrive.
        applyOverlayAppearance(settingsModel.settings)
        // Usage statistics (issues #214, #215): counts performed gestures on this Mac only. Without an
        // Application Support folder, tracking stays off and the failure is logged.
        let frontmostApps = foregroundApps
        if let directory = StatisticsLocation.live() {
            let tracking = UsageTrackingController(
                store: DirectoryUsageStore(directory: directory),
                frontmostBundleIdentifier: { frontmostApps.frontmostBundleIdentifier },
                isEnabled: settingsModel.settings.collectsStatistics
            )
            tracking.recorder.onWriteError = { error in
                Self.logger.error("Statistics write failed: \(String(describing: type(of: error)), privacy: .public)")
            }
            usageTracking = tracking
        } else {
            Self.logger.error("Statistics folder unavailable; tracking stays off")
            usageTracking = nil
        }
        let tracking = usageTracking
        if let tracking {
            wrappedCoordinator = makeWrappedCoordinator(recorder: tracking.recorder)
        }
        dispatcher.onPerform = { gesture, action in tracking?.gesturePerformed(gesture, action) }
        // Local references for the escaping closures below (issue #229).
        let searchController = searchMenuController
        let searchLaunch = searchLauncher
        let functionController = functionMenuController
        let source = MacGestureEventTap(
            trigger: settingsModel.settings.gestureTrigger,
            secondTrigger: settingsModel.settings.secondGestureTrigger,
            configuration: settingsModel.settings.recognizerConfiguration,
            feedback: gestureFeedback,
            menu: AppMenuTracker(apps: appliedLauncherApps),
            menuPresenter: menuPanel,
            // The same resolver as for every gesture, so the switch "App-Menü öffnen" (issue #53)
            // and profile overrides of ↓ (issue #12) apply without extra code.
            // (and never while a quit waits for confirmation, issue #77).
            opensMenu: { gesture in dispatcher.preview(gesture).opensMenu },
            // The ring centre is clamped to the screen, so the drawn and the clickable ring match.
            menuCenter: { AppKitAppMenuPanelSurface.center(for: $0) },
            onMenuSelection: { app in
                Self.menuLogger.info("Launch \(app.bundleIdentifier, privacy: .private)")
                tracking?.ringLaunched(app)
                // Deferred: LaunchServices never runs inside the event-tap callback.
                Task { @MainActor in launcher.launch(app) }
            },
            onMenuOpen: { gesture in tracking?.menuOpened(by: gesture) },
            // The search menu uses the same resolver as every gesture, so its switch and profile overrides apply.
            opensSearchMenu: { gesture in dispatcher.preview(gesture).opensSearchMenu },
            onSearchMenuRequest: { gesture, point in searchController.requestOpen(for: gesture, at: point) },
            // The function menu uses the same resolver, so its switch and profile overrides apply (issue #318).
            opensFunctionMenu: { gesture in dispatcher.preview(gesture).opensFunctionMenu },
            onFunctionMenuRequest: { gesture, point in functionController.requestOpen(for: gesture, at: point) },
            siteSource: siteSource,
            blockState: gestureBlockState(for: settingsModel.settings),
            isGestureDialogFrontmost: { [gestureDialog] point in gestureDialog.isFrontmost(at: point) },
            // Any press of the gesture trigger (gesture, capture, app menu, context menu) closes the help bar (issue #260).
            onTriggerPress: { [weak self] in
                searchController.cancelPendingOpen()
                functionController.cancelPendingOpen()
                searchLaunch.cancelPendingTyping()
                self?.helpBar.hide()
            },
            // Any trigger stroke that performs no gesture cancels a pending quit confirmation (issue #77).
            onStrokeWithoutGesture: { dispatcher.cancelPendingConfirmation() },
            onGesture: { gesture in
                // Unknown and disabled gestures produce no output (issue #53). Only symbols and
                // action names are logged, never coordinates.
                let resolution = dispatcher.dispatch(gesture)
                Self.logger.info("Gesture \(gesture.description, privacy: .private) -> \(resolution.description, privacy: .private)")
            }
        )
        eventTap = source
        // A quit that waits for its confirmation ends when the gesture dialog opens: the stroke for it would
        // only draw into the dialog.
        gestureDialog.onAttach = { dispatcher.cancelPendingConfirmation() }
        gestureCapture.attach(source)
        #if DEBUG
        strokeRecording.attach(source)
        #endif
        let permission = MacAccessibilityPermission()
        let controller = GestureInputController(source: source, permission: permission)
        controller.onStatusChange = { [weak self] status in
            self?.statusModel.status = status
            if status != .running {
                self?.helpBar.hide()
                // Paused or lost input ends a pending quit confirmation too (issue #77).
                self?.actionDispatcher?.cancelPendingConfirmation()
            }
            self?.searchMenuController.cancelPendingOpen()
            self?.functionMenuController.cancelPendingOpen()
            self?.searchLauncher.cancelPendingTyping()
            self?.tutorial.inputStatusDidChange()
            Self.logger.info("Gesture input status: \(String(describing: status), privacy: .public)")
        }
        controller.onPermissionChange = { [weak self] granted in
            self?.statusModel.isPermissionGranted = granted
            // First launch with permission, or permission granted later in this session (issue #98).
            // Deferred: this fires inside `activate()`, before the tap is started.
            guard granted else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.tutorial.startIfNeeded(isPermissionGranted: self.inputController?.isPermissionGranted ?? false)
            }
        }
        // A menu-bar-only app gets no Dock icon, app switcher entry or focus for its windows.
        // While the settings or the tutorial window is open Gesto therefore behaves like a normal app.
        settingsWindow.onWindowPresenceChange = { [weak self] isOpen in
            self?.updateRegularAppPresence()
            // A recording that waits for its stroke ends with the window.
            self?.gestureCapture.settingsWindowPresenceChanged(isOpen: isOpen)
        }
        tutorial.onWindowPresenceChange = { [weak self] _ in
            self?.updateRegularAppPresence()
        }
        releaseNotes.onWindowPresenceChange = { [weak self] _ in
            self?.updateRegularAppPresence()
        }
        // Restore pause before the first refresh, so a paused launch never installs the tap.
        controller.isEnabled = settingsModel.gesturesEnabled
        settingsModel.onChange = { [weak self] settings in
            self?.inputController?.isEnabled = settings.gesturesEnabled
            self?.actionDispatcher?.apply(settings)
            self?.applyLauncherApps(settings.launcherApps)
            self?.applyProfiles(settings)
            self?.applyGestureBlockState(settings)
            self?.applyGestureTrigger(settings)
            self?.applyOverlayAppearance(settings)
            self?.updateCheck.settingsDidChange(settings)
            self?.usageTracking?.apply(settings)
        }
        inputController = controller
        // Fallback for a missed or lagging permission notification: re-check when the user opens
        // the menu. Costs nothing until the user acts. Gesto has no other menus (LSUIElement).
        menuTrackingObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.inputController?.refresh()
            }
        }
        // Re-check settings state when the user returns, e.g. from System Settings.
        appActivationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshSettingsState()
            }
        }
        // Release notes (issue #242): decided before PermissionOnboarding marks the first launch as completed,
        // because the "prior installation" check reads that flag. The decision stores the version at once.
        let releaseNotesSelection = ReleaseNotesLaunchPolicy.run(
            current: AppVersion.shortVersion(in: Bundle.main.infoDictionary).flatMap { ReleaseVersion($0) },
            hasPriorInstallation: UserDefaultsReleaseNotesStore.hasPriorInstallation(in: .standard),
            store: UserDefaultsReleaseNotesStore()
        )
        // First launch without permission: window first, so the system prompt shown by
        // `activate()` ends up in front of it and keeps the focus.
        if PermissionOnboarding().shouldOpenPermissionsTab(isPermissionGranted: permission.isGranted) {
            presentSettingsWindow(tab: .permissions)
        }
        controller.activate()
        wrappedCoordinator?.start()
        // Shown after the gesture recognition has started; the window opens on the next main-actor turn.
        if let releaseNotesSelection {
            Task { @MainActor [weak self] in
                self?.releaseNotes.showAfterLaunch(releaseNotesSelection)
            }
        }
        // Update check (issue #133): once per launch, and only if the user turned it on. With the
        // setting off this returns without a request.
        Task { @MainActor [weak self] in
            await self?.updateCheck.checkAtLaunch()
        }
    }

    /// Hands changed menu apps to the icon cache and the event tap. Closes an open menu.
    private func applyLauncherApps(_ apps: MenuSlots<LauncherApp>) {
        guard apps != appliedLauncherApps else { return }
        appliedLauncherApps = apps
        launcherIcons.update(for: apps)
        eventTap?.setLauncherApps(apps)
    }

    /// Block state for the frontmost app (issue #112). Called on settings changes and app activations only.
    private func gestureBlockState(for settings: GestoSettings) -> GestureBlockState {
        let identifier = foregroundApps.frontmostBundleIdentifier
        return settings.gestureBlockState(
            frontmostBundleIdentifier: identifier,
            frontmostShowsWebsites: identifier.flatMap(SupportedBrowser.init(rawValue:)) != nil
        )
    }

    /// Hands the current block state to the event tap.
    /// Last tolerance handed to the tap, to call it only on a real change (issue #177).
    private var appliedRecognizer: RecognizerConfiguration?

    /// Pushes HUD and help bar position, trail look and tolerance to the overlays and the tap (issue #177).
    /// Runs on settings changes only; each target is touched only when its value changed, so nothing
    /// extra happens while the mouse moves.
    /// Hands a changed gesture trigger to the event tap (issue #260). Called on settings changes only. If the tap
    /// cannot be started again, the input controller reports it through its usual status.
    private func applyGestureTrigger(_ settings: GestoSettings) {
        helpBarMouseDownMonitor.setTriggers(settings.gestureTriggers)
        guard let eventTap, eventTap.triggers != settings.gestureTriggers else { return }
        if !eventTap.setTrigger(settings.gestureTrigger, second: settings.secondGestureTrigger) {
            inputController?.refresh()
        }
    }

    private func applyOverlayAppearance(_ settings: GestoSettings) {
        let appearance = FeedbackAppearance(settings)
        if feedbackSurface.appearance != appearance { feedbackSurface.appearance = appearance }
        if helpBarSurface.position != settings.helpBarPosition { helpBarSurface.position = settings.helpBarPosition }
        let recognizer = settings.recognizerConfiguration
        if appliedRecognizer != recognizer {
            appliedRecognizer = recognizer
            eventTap?.setRecognizerConfiguration(recognizer)
        }
    }

    private func applyGestureBlockState(_ settings: GestoSettings) {
        eventTap?.blockState = gestureBlockState(for: settings)
    }

    /// One app activation: block state first, so the next press is already right, then profile and help bar.
    private func handleWorkspaceActivation(_ bundleIdentifier: String?) {
        foregroundApps.recordActivation(bundleIdentifier: bundleIdentifier)
        applyGestureBlockState(settingsModel.settings)
        activationCoordinator.handleAppActivation(bundleIdentifier: bundleIdentifier)
        // At most one Accessibility call, deferred so block state and profile switch are not delayed (#307).
        Task { @MainActor [weak self] in self?.activateManualAccessibility() }
    }

    /// Hands changed global bindings (defaults plus the user's changes, issue #72), changed user
    /// app profiles (issue #73), or bundled profile diffs changed (issue #74) to the profile switcher,
    /// which overlays every profile on the globals. Settings changes only, never per event.
    private func applyProfiles(_ settings: GestoSettings) {
        guard let switcher = profileSwitcher else { return }
        let catalog = settings.profileCatalog(global: settings.globalBindings(defaults: actionMap), bundled: bundledBases, browserTemplate: .macOS)
        guard catalog != switcher.catalog else { return }
        switcher.replaceCatalog(catalog)
    }

    /// Loads the bundled profiles once, reports every problem, selects the profile of the
    /// frontmost app and follows app activations (issues #11, #12).
    private func startProfiles(dispatcher: GestureActionDispatcher) {
        let result = ProfileCatalog.load(BundleProfileStorage().loadProfileFiles(), global: actionMap)
        for error in result.errors {
            Self.profileLogger.error("\(error.description, privacy: .public)")
        }
        Self.profileLogger.info("Loaded \(result.catalog.profiles.count, privacy: .public) profiles")
        // The user's global bindings are what every profile is overlaid on; user profiles come from
        // the settings (issue #73) and are applied in the same catalog.
        bundledProfiles = result.catalog.profiles
        bundledBases = bundledProfiles.map { BundledProfileBase($0) }
        let catalog = settingsModel.settings.profileCatalog(global: settingsModel.settings.globalBindings(defaults: actionMap), bundled: bundledBases, browserTemplate: .macOS)
        let switcher = ProfileSwitcher(catalog: catalog, dispatcher: dispatcher)
        switcher.activate(bundleIdentifier: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        profileSwitcher = switcher
        workspaceActivationObserver = WorkspaceActivationObserver { [weak self] bundleIdentifier in
            self?.handleWorkspaceActivation(bundleIdentifier)
        }
        // At most one Accessibility call, deferred so block state and profile switch are not delayed (#307).
        Task { @MainActor [weak self] in self?.activateManualAccessibility() }
    }

    /// Switches to the profile of the newly activated app, if it changed.
    private func activateProfile(for bundleIdentifier: String?) {
        guard let switcher = profileSwitcher, switcher.activate(bundleIdentifier: bundleIdentifier) else { return }
        Self.profileLogger.debug("Active profile: \(switcher.activeProfile?.source ?? "global", privacy: .private)")
    }

    /// Opens the Accessibility pane in System Settings.
    func openAccessibilitySettings() {
        inputController?.openPermissionSettings()
    }

    /// Shows the settings window on the next main-actor turn, after the status menu closed,
    /// so activation does not race the menu's tracking loop (same pattern as the fixture export).
    func showSettingsWindow(tab: SettingsTab? = nil) {
        Task { @MainActor [weak self] in
            self?.presentSettingsWindow(tab: tab)
        }
    }

    /// Status menu: blocks the website of the last app other than Gesto (the browser in front) and
    /// confirms it in the HUD (issue #113). Deferred until the menu closed. Never logs the host.
    func disableGesturesOnCurrentSite() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let outcome = self.settingsModel.disableCurrentSite(host: self.manualSiteReader.currentHost())
            self.gestureFeedback.showTransientText(BlockedSettingsModel.hudText(for: outcome))
        }
    }

    /// Re-checks permission and login-item state, then shows the window.
    private func presentSettingsWindow(tab: SettingsTab?) {
        refreshSettingsState()
        settingsWindow.show(tab: tab)
    }

    /// `true`: normal app (Dock icon, ⌘Tab, menu bar). `false`: menu-bar-only app (`LSUIElement`).
    private func setRegularAppPresence(_ isRegular: Bool) {
        let policy: NSApplication.ActivationPolicy = isRegular ? .regular : .accessory
        if !NSApp.setActivationPolicy(policy) {
            Self.logger.error("Could not switch the activation policy")
        }
    }

    /// Regular app while the settings, the tutorial or the release notes window is open, menu-bar-only otherwise.
    private func updateRegularAppPresence() {
        setRegularAppPresence(
            settingsWindow.isWindowOpen || tutorial.isWindowOpen || releaseNotes.isWindowOpen || wrappedWindow.isWindowOpen
        )
    }

    /// "Neuerungen" in the About tab (issue #242): the whole history, on the next main-actor turn.
    func showReleaseNotes() {
        Task { @MainActor [weak self] in
            self?.releaseNotes.showAll()
        }
    }

    /// Opens the Wrapped of a year from the status menu, on the next main-actor turn so the menu closes first.
    func openWrapped(year: Int) {
        Task { @MainActor [weak self] in
            await self?.wrappedCoordinator?.openWrapped(year: year)
        }
    }

    /// The Wrapped composition: the coordinator needs the recorder, so it exists only with the usage tracking.
    private func makeWrappedCoordinator(recorder: UsageRecorder) -> WrappedCoordinator {
        WrappedCoordinator(
            recorder: recorder,
            menu: wrappedMenu,
            notifications: wrappedNotifier,
            window: wrappedWindow,
            bindings: { [weak self] in
                guard let settings = self?.settingsModel.settings else { return (ActionBindings(), []) }
                var disabled = settings.disabledActions
                // Without any search menu entry, the search menu cannot be used, so it is not suggested either.
                if settings.enabledSearchMenuEntries.isEmpty {
                    disabled.insert(.searchMenu)
                }
                return (settings.globalBindings(defaults: ActionMap.globalDefaults), disabled)
            },
            userShortcuts: { [weak self] in self?.settingsModel.settings.userShortcuts ?? [] },
            appName: { LauncherAppReader.installedApp(bundleIdentifier: $0)?.name },
            exporter: SavePanelWrappedExporter(),
            showError: { message in
                // The app is an accessory app: without activation the alert can stay behind other windows.
                NSApp.activate()
                let alert = NSAlert()
                alert.messageText = message
                alert.runModal()
            }
        )
    }

    #if DEBUG
    /// Debug preview with the sample report, from the status menu.
    func showWrappedSample() {
        Task { @MainActor [weak self] in
            self?.wrappedCoordinator?.openSamplePreview()
        }
    }

    /// Debug preview of the current year from the real data, from the status menu.
    func previewWrappedCurrentYear() {
        Task { @MainActor [weak self] in
            await self?.wrappedCoordinator?.openPreviewOfCurrentYear()
        }
    }

    /// Debug: a test notification right away, from the status menu.
    func sendTestWrappedNotification() {
        Task { @MainActor [weak self] in
            await self?.wrappedCoordinator?.sendTestNotification()
        }
    }
    #endif

    /// Opens the tutorial at step 1 on the next main-actor turn, regardless of the one-time flag.
    /// Called by "Tutorial erneut starten" in the general settings tab (issue #103).
    func startTutorial() {
        Task { @MainActor [weak self] in
            self?.tutorial.start()
        }
    }

    /// Event-driven re-check (window open, app activation). Each call is one cheap system query.
    private func refreshSettingsState() {
        inputController?.refresh()
        launchAtLogin.refresh()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Always waits for the write chain, not only for a non-empty buffer: a write that is already
        // running must finish too. The wait is capped (issue #214).
        guard let usageTracking else { return .terminateNow }
        Task { @MainActor in
            await usageTracking.flushBeforeTermination()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let menuTrackingObserver {
            NotificationCenter.default.removeObserver(menuTrackingObserver)
        }
        if let appActivationObserver {
            NotificationCenter.default.removeObserver(appActivationObserver)
        }
        workspaceActivationObserver?.invalidate()
        usageTracking?.invalidate()
        wrappedCoordinator?.invalidate()
        inputController?.deactivate()
        // A download or verification that is still running is stopped and its work directory removed, as the
        // privacy text promises (issue #196). An install that already swapped the app is not touched: its work
        // directory holds the old app, which the relaunch helper removes after Gesto has quit.
        updateCheck.install.cancel()
    }
}
