import GestoCore

/// Coordinates app activation events with profile switching, HUD linger dismissal, and the help bar (issue #29).
@MainActor
final class AppActivationCoordinator {
    private let ownBundleIdentifier: String?
    private let helpBar: HelpBarController
    private let gestureFeedback: GestureFeedbackController
    private let status: () -> GestureInputStatus
    private let settings: () -> GestoSettings
    private let isMenuOpen: () -> Bool
    private let dismissMenu: () -> Void
    private let activateProfile: (String?) -> Void
    private let catalog: () -> ProfileCatalog?
    private let cancelPendingConfirmation: () -> Void

    init(
        ownBundleIdentifier: String?,
        helpBar: HelpBarController,
        gestureFeedback: GestureFeedbackController,
        status: @escaping () -> GestureInputStatus,
        settings: @escaping () -> GestoSettings,
        isMenuOpen: @escaping () -> Bool,
        dismissMenu: @escaping () -> Void,
        activateProfile: @escaping (String?) -> Void,
        catalog: @escaping () -> ProfileCatalog?,
        cancelPendingConfirmation: @escaping () -> Void = {}
    ) {
        self.ownBundleIdentifier = ownBundleIdentifier
        self.helpBar = helpBar
        self.gestureFeedback = gestureFeedback
        self.status = status
        self.settings = settings
        self.isMenuOpen = isMenuOpen
        self.dismissMenu = dismissMenu
        self.activateProfile = activateProfile
        self.catalog = catalog
        self.cancelPendingConfirmation = cancelPendingConfirmation
    }

    /// One app activation (issues #12, #29). The profile switch runs first because it closes the app
    /// menu, which `showHelpBar` would otherwise refuse; then the help bar is shown or hidden.
    /// A blocked app (issue #106) hides the help bar: gestures are off there, so its hints would be wrong.
    func handleAppActivation(bundleIdentifier: String?) {
        // A pending quit confirmation belongs to the app it was started in (issue #77).
        cancelPendingConfirmation()
        // An app switch closes the menu: it belongs to the app it was opened over.
        dismissMenu()
        activateProfile(bundleIdentifier)
        if settings().isAppDisabled(bundleIdentifier: bundleIdentifier) {
            helpBar.hide()
            return
        }
        switch HelpBarActivationPolicy.decision(
            forActivatedBundleIdentifier: bundleIdentifier,
            ownBundleIdentifier: ownBundleIdentifier,
            showsOnActivation: settings().showsHelpBarOnActivation,
            status: status()
        ) {
        case .show: showHelpBar(for: bundleIdentifier)
        case .hide: helpBar.hide()
        case .ignore: break
        }
    }

    /// Shows the effective gestures of `bundleIdentifier` in the help bar. Called on app activation (#29)
    /// and from the Debug menu. Does nothing while gestures are not running, a stroke is visible or the app menu is open.
    func showHelpBar(for bundleIdentifier: String?) {
        guard status() == .running,
              !gestureFeedback.isStrokeVisible,
              !isMenuOpen(),
              let catalog = catalog() else { return }
        let currentSettings = settings()
        let lines = catalog.helpBarBindings(
            forBundleIdentifier: bundleIdentifier,
            disabledActions: currentSettings.disabledActions,
            limit: HelpBarController.maximumEntries
        ).map(ActionPresentation.hintText(for:))
        guard !lines.isEmpty else {
            helpBar.hide()
            return
        }
        helpBar.displayDuration = .seconds(currentSettings.helpBarDurationSeconds)
        // The help bar and the HUD share the bottom of the screen: a lingering HUD after the gesture
        // that switched apps ends now.
        gestureFeedback.endLinger()
        helpBar.show(lines)
    }
}
