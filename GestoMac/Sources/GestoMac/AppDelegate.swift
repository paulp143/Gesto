import AppKit
import GestoCore
import os

/// Owns the system-wide gesture input for the app's lifetime.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "gesture")
    private static let profileLogger = Logger(subsystem: "com.paulp143.gesto", category: "profile")
    private static let menuLogger = Logger(subsystem: "com.paulp143.gesto", category: "menu")

    /// Observed by the menu. Created with the delegate so it exists before the scene renders.
    let statusModel = GestureStatusModel()
    /// Persisted user settings (issue #49). Loaded once; changes apply immediately.
    let settingsModel = SettingsModel(store: SettingsStore(storage: UserDefaultsSettingsStorage()))
    /// Launch at login (issue #50). Reads the system state only when the settings window opens
    /// or the app becomes active.
    let launchAtLogin = LaunchAtLoginModel(service: SMAppServiceLoginItem())
    /// Global bindings (issue #52): base of every profile, shown in the gestures tab.
    private let actionMap = ActionMap.globalDefaults
    #if DEBUG
    /// Debug-only fixture recording (issue #8). Created with the delegate so the menu can bind before launch.
    let strokeRecording = StrokeRecordingController()
    #endif
    /// Gesto's settings window. Lazy so the factory can reference the models and `self`. The
    /// window itself is created only when the user opens it and released when it closes.
    private lazy var settingsWindow = SettingsWindowController(factory: AppKitSettingsWindowFactory(
        dependencies: SettingsDependencies(
            status: statusModel,
            settings: settingsModel,
            launchAtLogin: launchAtLogin,
            actionMap: actionMap,
            openAccessibilitySettings: { [weak self] in self?.openAccessibilitySettings() },
            launcherIcons: launcherIcons,
            applicationPicker: OpenPanelApplicationPicker(),
            gestureCapture: gestureCapture
        )
    ))
    /// Live stroke feedback: trail and direction HUD. Its windows are created on the first
    /// visible stroke only.
    private lazy var gestureFeedback = GestureFeedbackController(
        surface: AppKitGestureFeedbackSurface(),
        timer: TaskOneShotTimer(),
        label: { [weak self] gesture in self?.feedbackLabel(for: gesture) },
        hints: { [weak self] gesture in self?.feedbackHints(for: gesture) ?? [] }
    )
    /// Icons of the app menu (issue #24). Loaded at launch and when the apps change, never per event.
    private let launcherIcons = LauncherIconCache()
    /// Records the gesture of a system function for the settings (issue #25). Attached to the tap at launch.
    private let gestureCapture = GestureCaptureController()
    /// App menu panel. Its window is created when the menu opens for the first time.
    private lazy var menuPanel = AppMenuPanelController(surface: AppKitAppMenuPanelSurface(icons: launcherIcons))
    /// Help bar at the bottom of the screen (issue #28). Its window is created on the first show;
    /// while hidden it has no timer and no event tap.
    private lazy var helpBar = HelpBarController(
        surface: AppKitHelpBarSurface(),
        timer: TaskOneShotTimer(),
        mouseDownMonitor: SystemMouseDownMonitor()
    )
    /// Starts or activates the app the user clicked in the menu.
    private let appLauncher = WorkspaceAppLauncher()
    /// The apps the menu and the icon cache currently use, to react only to real changes.
    private var appliedLauncherApps = MenuSlots<LauncherApp>.empty
    /// The system function gestures the profile switcher currently uses, to react only to real changes.
    private var appliedSystemFunctionGestures: [SystemFunction: Gesture] = [:]
    private var eventTap: MacGestureEventTap?
    private var inputController: GestureInputController?
    private var actionDispatcher: GestureActionDispatcher?
    /// Selects the profile of the active app (issue #12). Created at launch.
    private var profileSwitcher: ProfileSwitcher?
    /// App activation notifications for the profile switch and the help bar (issue #29).
    private var workspaceActivationObserver: WorkspaceActivationObserver?
    /// Gesto's own bundle identifier, read once. Activating Gesto hides the help bar (issue #29).
    private let ownBundleIdentifier = Bundle.main.bundleIdentifier
    private var menuTrackingObserver: (any NSObjectProtocol)?
    private var appActivationObserver: (any NSObjectProtocol)?

    /// Name of the action for the bottom HUD, with a note if its switch is off. `nil` if unbound.
    private func feedbackLabel(for gesture: Gesture) -> String? {
        // While the settings wait for a gesture to record, the HUD names the recording, not an action.
        if gestureCapture.isCapturing { return GestureCaptureController.hudLabel }
        guard let resolution = actionDispatcher?.resolver.resolve(gesture) else { return nil }
        switch resolution {
        case .unbound:
            return nil
        case .enabled(let action):
            return ActionPresentation.title(for: action)
        case .disabled(let action):
            return "\(ActionPresentation.title(for: action)) (aus)"
        }
    }

    /// Possible next gestures for the bottom HUD (issue #27): enabled bindings of the active
    /// profile, or of the globals without a profile, that extend `gesture`. Empty while the
    /// settings wait for a gesture to record.
    private func feedbackHints(for gesture: Gesture) -> [String] {
        if gestureCapture.isCapturing { return [] }
        guard let resolver = actionDispatcher?.resolver else { return [] }
        return resolver.continuations(of: gesture, limit: GestureFeedbackController.maximumHints)
            .map(ActionPresentation.hintText(for:))
    }

    /// Shows the effective gestures of `bundleIdentifier` in the help bar. Called on app activation (#29)
    /// and from the Debug menu. Does nothing while gestures are not running, a stroke is visible or the app menu is open.
    func showHelpBar(for bundleIdentifier: String?) {
        guard statusModel.status == .running,
              !gestureFeedback.isStrokeVisible,
              eventTap?.isMenuOpen != true,
              let catalog = profileSwitcher?.catalog else { return }
        let settings = settingsModel.settings
        helpBar.displayDuration = .seconds(settings.helpBarDurationSeconds)
        // The help bar and the HUD share the bottom of the screen: a lingering HUD after the gesture
        // that switched apps ends now.
        gestureFeedback.endLinger()
        helpBar.show(catalog.helpBarBindings(
            forBundleIdentifier: bundleIdentifier,
            disabledActions: settings.disabledActions,
            limit: HelpBarController.maximumEntries
        ).map(ActionPresentation.hintText(for:)))
    }

    /// Manual trigger (Debug status menu): on the next main-actor turn, after the menu closed,
    /// for the frontmost app.
    func showHelpBarForFrontmostApp() {
        Task { @MainActor [weak self] in
            self?.showHelpBar(for: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Shortcuts for gestures, media keys and Mission Control for the system functions (issue #25).
        let performer = RoutingActionPerformer(
            shortcuts: MacShortcutActionPerformer(),
            systemFunctions: MacSystemFunctionPerformer()
        )
        let dispatcher = GestureActionDispatcher(
            resolver: ActionResolver(map: actionMap),
            performer: performer
        )
        dispatcher.apply(settingsModel.settings)
        actionDispatcher = dispatcher
        startProfiles(dispatcher: dispatcher)
        appliedLauncherApps = settingsModel.settings.launcherApps
        launcherIcons.update(for: appliedLauncherApps)
        let launcher = appLauncher
        let source = MacGestureEventTap(
            feedback: gestureFeedback,
            menu: AppMenuTracker(apps: appliedLauncherApps),
            menuPresenter: menuPanel,
            // The same resolver as for every gesture, so the switch "App-Menü öffnen" (issue #53)
            // and profile overrides of ↓ (issue #12) apply without extra code.
            opensMenu: { gesture in dispatcher.resolver.resolve(gesture).opensMenu },
            // The ring centre is clamped to the screen, so the drawn and the clickable ring match.
            menuCenter: { AppKitAppMenuPanelSurface.center(for: $0) },
            onMenuSelection: { app in
                Self.menuLogger.info("Launch \(app.bundleIdentifier, privacy: .private)")
                // Deferred: LaunchServices never runs inside the event-tap callback.
                Task { @MainActor in launcher.launch(app) }
            },
            // Any right-button press (gesture, capture, app menu, context menu) closes the help bar.
            onTriggerPress: { [weak self] in self?.helpBar.hide() },
            onGesture: { gesture in
                // Unknown and disabled gestures produce no output (issue #53). Only symbols and
                // action names are logged, never coordinates.
                let resolution = dispatcher.dispatch(gesture)
                Self.logger.info("Gesture \(gesture.description, privacy: .private) -> \(resolution.description, privacy: .private)")
            }
        )
        eventTap = source
        gestureCapture.attach(source)
        #if DEBUG
        strokeRecording.attach(source)
        #endif
        let permission = MacAccessibilityPermission()
        let controller = GestureInputController(source: source, permission: permission)
        controller.onStatusChange = { [weak self] status in
            self?.statusModel.status = status
            if status != .running { self?.helpBar.hide() }
            Self.logger.info("Gesture input status: \(String(describing: status), privacy: .public)")
        }
        controller.onPermissionChange = { [weak self] granted in
            self?.statusModel.isPermissionGranted = granted
        }
        // A menu-bar-only app gets no Dock icon, app switcher entry or focus for its windows.
        // While the settings window is open Gesto therefore behaves like a normal app.
        settingsWindow.onWindowPresenceChange = { [weak self] isOpen in
            self?.setRegularAppPresence(isOpen)
            // A recording that waits for its stroke ends with the window.
            if !isOpen { self?.gestureCapture.cancelCapture() }
        }
        // Restore pause before the first refresh, so a paused launch never installs the tap.
        controller.isEnabled = settingsModel.gesturesEnabled
        settingsModel.onChange = { [weak self] settings in
            self?.inputController?.isEnabled = settings.gesturesEnabled
            self?.actionDispatcher?.apply(settings)
            self?.applyLauncherApps(settings.launcherApps)
            self?.applySystemFunctionGestures(settings.systemFunctionGestures)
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
        // First launch without permission: window first, so the system prompt shown by
        // `activate()` ends up in front of it and keeps the focus.
        if PermissionOnboarding().shouldOpenPermissionsTab(isPermissionGranted: permission.isGranted) {
            presentSettingsWindow(tab: .permissions)
        }
        controller.activate()
    }

    /// Hands changed menu apps to the icon cache and the event tap. Closes an open menu.
    private func applyLauncherApps(_ apps: MenuSlots<LauncherApp>) {
        guard apps != appliedLauncherApps else { return }
        appliedLauncherApps = apps
        launcherIcons.update(for: apps)
        eventTap?.setLauncherApps(apps)
    }

    /// The global bindings: the defaults plus the user's system function gestures (issue #25).
    private func globalBindings(systemFunctions: [SystemFunction: Gesture]) -> ActionBindings {
        ActionBindings.global(defaults: actionMap, systemFunctions: systemFunctions)
    }

    /// Hands changed system function gestures to the profile switcher, which overlays every profile
    /// on the new global bindings. Settings changes only, never per event.
    private func applySystemFunctionGestures(_ gestures: [SystemFunction: Gesture]) {
        guard gestures != appliedSystemFunctionGestures else { return }
        appliedSystemFunctionGestures = gestures
        profileSwitcher?.replaceGlobalBindings(globalBindings(systemFunctions: gestures))
    }

    /// Loads the bundled profiles once, reports every problem, selects the profile of the
    /// frontmost app and follows app activations (issues #11, #12).
    private func startProfiles(dispatcher: GestureActionDispatcher) {
        let result = ProfileCatalog.load(BundleProfileStorage().loadProfileFiles(), global: actionMap)
        for error in result.errors {
            Self.profileLogger.error("\(error.description, privacy: .public)")
        }
        Self.profileLogger.info("Loaded \(result.catalog.profiles.count, privacy: .public) profiles")
        // The system function gestures belong to the global bindings every profile is overlaid on.
        appliedSystemFunctionGestures = settingsModel.settings.systemFunctionGestures
        let catalog = result.catalog.replacingGlobal(globalBindings(systemFunctions: appliedSystemFunctionGestures))
        let switcher = ProfileSwitcher(catalog: catalog, dispatcher: dispatcher)
        switcher.activate(bundleIdentifier: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        profileSwitcher = switcher
        workspaceActivationObserver = WorkspaceActivationObserver { [weak self] bundleIdentifier in
            self?.handleAppActivation(bundleIdentifier: bundleIdentifier)
        }
    }

    /// One app activation (issues #12, #29). The profile switch runs first because it closes the app
    /// menu, which `showHelpBar` would otherwise refuse; then the help bar is shown or hidden.
    private func handleAppActivation(bundleIdentifier: String?) {
        activateProfile(for: bundleIdentifier)
        switch HelpBarActivationPolicy.decision(
            forActivatedBundleIdentifier: bundleIdentifier,
            ownBundleIdentifier: ownBundleIdentifier,
            showsOnActivation: settingsModel.settings.showsHelpBarOnActivation,
            status: statusModel.status
        ) {
        case .show: showHelpBar(for: bundleIdentifier)
        case .hide: helpBar.hide()
        case .ignore: break
        }
    }

    /// Switches to the profile of the newly activated app, if it changed.
    private func activateProfile(for bundleIdentifier: String?) {
        // An app switch closes the menu: it belongs to the app it was opened over.
        eventTap?.dismissMenu()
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

    /// Event-driven re-check (window open, app activation). Each call is one cheap system query.
    private func refreshSettingsState() {
        inputController?.refresh()
        launchAtLogin.refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let menuTrackingObserver {
            NotificationCenter.default.removeObserver(menuTrackingObserver)
        }
        if let appActivationObserver {
            NotificationCenter.default.removeObserver(appActivationObserver)
        }
        workspaceActivationObserver?.invalidate()
        inputController?.deactivate()
    }
}
