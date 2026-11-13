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
            openAccessibilitySettings: { [weak self] in self?.openAccessibilitySettings() }
        )
    ))
    /// Live stroke feedback: trail and direction HUD. Its windows are created on the first
    /// visible stroke only.
    private lazy var gestureFeedback = GestureFeedbackController(
        surface: AppKitGestureFeedbackSurface(),
        timer: TaskOneShotTimer(),
        label: { [weak self] gesture in self?.feedbackLabel(for: gesture) }
    )
    /// App menu panel (issue #24). Its window is created when the menu opens for the first time.
    private lazy var menuPanel = MenuPanelController(surface: AppKitMenuPanelSurface())
    private var eventTap: MacGestureEventTap?
    private var inputController: GestureInputController?
    private var actionDispatcher: GestureActionDispatcher?
    /// Selects the profile of the active app (issue #12). Created at launch.
    private var profileSwitcher: ProfileSwitcher?
    /// App activation notifications for the profile switch.
    private var workspaceActivationObserver: WorkspaceActivationObserver?
    private var menuTrackingObserver: (any NSObjectProtocol)?
    private var appActivationObserver: (any NSObjectProtocol)?

    /// Name of the action for the bottom HUD, with a note if its switch is off. `nil` if unbound.
    private func feedbackLabel(for gesture: Gesture) -> String? {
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

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One shortcut performer for gestures and for the menu.
        let shortcutPerformer = MacShortcutActionPerformer()
        let dispatcher = GestureActionDispatcher(
            resolver: ActionResolver(map: actionMap),
            performer: shortcutPerformer
        )
        dispatcher.apply(settingsModel.settings)
        actionDispatcher = dispatcher
        startProfiles(dispatcher: dispatcher)
        let menuPerformer = MacMenuActionPerformer(shortcuts: shortcutPerformer, system: MacSystemFunctionPerformer())
        let source = MacGestureEventTap(
            feedback: gestureFeedback,
            menu: MenuTracker(layout: loadMenu()),
            menuPresenter: menuPanel,
            // The same resolver as for every gesture, so the switch "App-Menü öffnen" (issue #53)
            // and profile overrides of ↓ (issue #12) apply without extra code.
            opensMenu: { gesture in dispatcher.resolver.resolve(gesture).opensMenu },
            onMenuSelection: { action in
                menuPerformer.perform(action)
                Self.menuLogger.info("Menu action \(action.description, privacy: .private)")
            },
            onGesture: { gesture in
                // Unknown and disabled gestures produce no output (issue #53). Only symbols and
                // action names are logged, never coordinates.
                let resolution = dispatcher.dispatch(gesture)
                Self.logger.info("Gesture \(gesture.description, privacy: .private) -> \(resolution.description, privacy: .private)")
            }
        )
        eventTap = source
        #if DEBUG
        strokeRecording.attach(source)
        #endif
        let permission = MacAccessibilityPermission()
        let controller = GestureInputController(source: source, permission: permission)
        controller.onStatusChange = { [weak self] status in
            self?.statusModel.status = status
            Self.logger.info("Gesture input status: \(String(describing: status), privacy: .public)")
        }
        controller.onPermissionChange = { [weak self] granted in
            self?.statusModel.isPermissionGranted = granted
        }
        // A menu-bar-only app gets no Dock icon, app switcher entry or focus for its windows.
        // While the settings window is open Gesto therefore behaves like a normal app.
        settingsWindow.onWindowPresenceChange = { [weak self] isOpen in
            self?.setRegularAppPresence(isOpen)
        }
        // Restore pause before the first refresh, so a paused launch never installs the tap.
        controller.isEnabled = settingsModel.gesturesEnabled
        settingsModel.onChange = { [weak self] settings in
            self?.inputController?.isEnabled = settings.gesturesEnabled
            self?.actionDispatcher?.apply(settings)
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

    /// Chooses the menu layout once at launch: the user file `menu.json` if it is usable, else the
    /// bundled default. Every problem is logged, with file names only (issue #23).
    private func loadMenu() -> MenuLayout {
        let storage = MenuFileStorage()
        let result = MenuLoader.load(bundled: storage.loadBundledFile(), user: storage.loadUserFile())
        for error in result.errors {
            Self.menuLogger.error("\(error.description, privacy: .public)")
        }
        let source: String = switch result.source {
        case .user: "user"
        case .bundled: "bundled"
        case .none: "none"
        }
        Self.menuLogger.info("Menu layout: \(source, privacy: .public), \(result.layout.root.occupiedCount, privacy: .public) slots")
        return result.layout
    }

    /// Loads the bundled profiles once, reports every problem, selects the profile of the
    /// frontmost app and follows app activations (issues #11, #12).
    private func startProfiles(dispatcher: GestureActionDispatcher) {
        let result = ProfileCatalog.load(BundleProfileStorage().loadProfileFiles(), global: actionMap)
        for error in result.errors {
            Self.profileLogger.error("\(error.description, privacy: .public)")
        }
        Self.profileLogger.info("Loaded \(result.catalog.profiles.count, privacy: .public) profiles")
        let switcher = ProfileSwitcher(catalog: result.catalog, dispatcher: dispatcher)
        switcher.activate(bundleIdentifier: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        profileSwitcher = switcher
        workspaceActivationObserver = WorkspaceActivationObserver { [weak self] bundleIdentifier in
            self?.activateProfile(for: bundleIdentifier)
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
