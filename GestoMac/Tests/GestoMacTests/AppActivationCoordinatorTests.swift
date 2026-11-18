import GestoCore
import Testing

@MainActor
@Suite("App activation coordinator")
struct AppActivationCoordinatorTests {
    @MainActor
    private final class Harness {
        let helpBarSurface = RecordingHelpBarSurface()
        let helpBarTimer = ManualOneShotTimer()
        let mouseDownMonitor = FakeMouseDownMonitor()
        let feedbackSurface = RecordingFeedbackSurface()
        let feedbackTimer = ManualOneShotTimer()
        let helpBar: HelpBarController
        let feedback: GestureFeedbackController
        lazy var coordinator = AppActivationCoordinator(
            ownBundleIdentifier: ownBundleIdentifier,
            helpBar: helpBar,
            gestureFeedback: feedback,
            status: { [unowned self] in self.status },
            settings: { [unowned self] in self.settings },
            isMenuOpen: { [unowned self] in self.menuOpen },
            dismissMenu: { [unowned self] in
                self.menuOpen = false
                self.events.append("dismissMenu")
            },
            activateProfile: { [unowned self] bundleID in
                self.events.append("activateProfile:\(bundleID ?? "nil")")
            },
            catalog: { [unowned self] in self.catalog },
            cancelPendingConfirmation: { [unowned self] in self.events.append("cancelConfirmation") }
        )

        private let ownBundleIdentifier: String?
        var status: GestureInputStatus = .running
        var settings = GestoSettings()
        var menuOpen = false
        var events: [String] = []
        var catalog: ProfileCatalog? = ProfileCatalog(global: ActionMap.globalDefaults, profiles: [])

        init(ownBundleIdentifier: String? = "com.paulp143.gesto") {
            self.ownBundleIdentifier = ownBundleIdentifier
            self.helpBar = HelpBarController(
                surface: helpBarSurface,
                timer: helpBarTimer,
                mouseDownMonitor: mouseDownMonitor
            )
            self.feedback = GestureFeedbackController(
                surface: feedbackSurface,
                timer: feedbackTimer,
                label: { _ in "Zurück" }
            )
        }

        func startStroke() {
            let origin = GesturePoint(x: 0, y: 0, timestamp: 0)
            let next = GesturePoint(x: 20, y: 0, timestamp: 0)
            feedback.present(.update(StrokeFeedbackUpdate(
                isFirst: true,
                origin: origin,
                point: next,
                addedDirection: .right,
                isOverflowed: false
            )))
        }

        func startLingeringHUD() {
            startStroke()
            feedback.present(.end(.recognized(Gesture(.right))))
        }
    }

    @Test("activating another app dismisses menu, switches profile, ends HUD linger, and shows help bar")
    func activatingExternalAppShowsHelpBarAndEndsLinger() {
        let harness = Harness()
        harness.settings.setHelpBarDuration(seconds: 7)
        harness.menuOpen = true
        harness.startLingeringHUD()

        harness.coordinator.handleAppActivation(bundleIdentifier: "com.apple.finder")

        #expect(harness.events == ["cancelConfirmation", "dismissMenu", "activateProfile:com.apple.finder"])
        #expect(harness.feedbackSurface.calls.last == .hideHUD)
        #expect(harness.helpBar.isVisible)
        #expect(harness.helpBar.displayDuration == .seconds(7))
        #expect(harness.helpBarSurface.calls.count == 1)
    }

    @Test("activating Gesto itself hides a visible help bar regardless of case")
    func activatingOwnAppHidesHelpBar() {
        let harness = Harness()
        harness.coordinator.handleAppActivation(bundleIdentifier: "com.apple.finder")
        #expect(harness.helpBar.isVisible)

        harness.coordinator.handleAppActivation(bundleIdentifier: "COM.PAULP143.GESTO")
        #expect(!harness.helpBar.isVisible)
        #expect(harness.helpBarSurface.calls.last == .hide)
    }

    @Test("toggle off ignores activation but manual showHelpBar still displays")
    func toggleOffIgnoresActivationButAllowsManualTrigger() {
        let harness = Harness()
        harness.coordinator.handleAppActivation(bundleIdentifier: "com.apple.finder")
        #expect(harness.helpBar.isVisible)

        harness.settings.showsHelpBarOnActivation = false
        harness.coordinator.handleAppActivation(bundleIdentifier: "com.apple.TextEdit")
        #expect(harness.helpBarSurface.calls.count == 1)

        harness.helpBar.hide()
        harness.coordinator.showHelpBar(for: "com.apple.TextEdit")
        #expect(harness.helpBar.isVisible)
    }

    @Test("showHelpBar does nothing while stroke is visible, menu is open, or gestures are not running")
    func showHelpBarGuardsBlockDisplay() {
        let harness = Harness()

        harness.startStroke()
        harness.coordinator.showHelpBar(for: "com.apple.finder")
        #expect(!harness.helpBar.isVisible)
        harness.feedback.present(.end(.discarded))

        harness.menuOpen = true
        harness.coordinator.showHelpBar(for: "com.apple.finder")
        #expect(!harness.helpBar.isVisible)
        harness.menuOpen = false

        harness.status = .paused
        harness.coordinator.showHelpBar(for: "com.apple.finder")
        #expect(!harness.helpBar.isVisible)
    }

    @Test("empty bindings hide a visible help bar without ending a lingering HUD")
    func emptyBindingsHideHelpBarWithoutEndingLinger() {
        let harness = Harness()
        harness.coordinator.showHelpBar(for: "com.apple.finder")
        #expect(harness.helpBar.isVisible)

        harness.startLingeringHUD()
        let hudCallsBefore = harness.feedbackSurface.calls.count
        harness.catalog = ProfileCatalog(global: ActionMap(), profiles: [])

        harness.coordinator.showHelpBar(for: "com.apple.finder")

        #expect(!harness.helpBar.isVisible)
        #expect(harness.helpBarSurface.calls.last == .hide)
        #expect(harness.feedbackSurface.calls.count == hudCallsBefore)
    }

    @Test("activating a blocked app hides a visible help bar and does not show it (issue #106)")
    func blockedAppHidesHelpBar() {
        let harness = Harness()
        harness.settings.disableApp(LauncherApp(bundleIdentifier: "com.a", name: "A")!, reservedBundleIdentifiers: [])
        harness.coordinator.handleAppActivation(bundleIdentifier: "com.apple.finder")
        #expect(harness.helpBar.isVisible)

        harness.coordinator.handleAppActivation(bundleIdentifier: "com.a")
        #expect(!harness.helpBar.isVisible)
        #expect(harness.helpBarSurface.calls.last == .hide)
    }

    @Test("a blocked app still switches the profile and cancels a pending confirmation")
    func blockedAppStillSwitchesProfileAndCancelsConfirmation() {
        let harness = Harness()
        harness.settings.disableApp(LauncherApp(bundleIdentifier: "com.a", name: "A")!, reservedBundleIdentifiers: [])
        harness.coordinator.handleAppActivation(bundleIdentifier: "com.a")
        #expect(harness.events == ["cancelConfirmation", "dismissMenu", "activateProfile:com.a"])
    }

    @Test("blocked app matches case-insensitively")
    func blockedAppMatchesCaseInsensitive() {
        let harness = Harness()
        harness.settings.disableApp(LauncherApp(bundleIdentifier: "com.a", name: "A")!, reservedBundleIdentifiers: [])
        harness.coordinator.handleAppActivation(bundleIdentifier: "com.apple.finder")
        harness.coordinator.handleAppActivation(bundleIdentifier: "COM.A")
        #expect(!harness.helpBar.isVisible)
    }
}
