import Testing
@testable import GestoCore

@Suite("Help bar activation policy")
struct HelpBarActivationPolicyTests {
    private let own = "com.paulp143.gesto"
    private let finder = "com.apple.finder"

    @Test("another app shows the help bar while gestures run")
    func showsForAnotherAppWhileRunning() {
        #expect(decision(finder) == .show)
    }

    @Test("an app without bundle identifier shows the help bar for the globals")
    func showsForANilBundleIdentifier() {
        #expect(decision(nil) == .show)
    }

    @Test("activating Gesto itself hides the help bar regardless of case")
    func hidesWhenGestoItselfIsActivated() {
        #expect(decision(own) == .hide)
        #expect(decision("COM.PAULP143.GESTO") == .hide)
    }

    @Test("a missing own identifier never hides for a nil activation")
    func nilOwnIdentifierNeverHides() {
        #expect(decision(nil, ownBundleIdentifier: nil) == .show)
    }

    @Test("the toggle off ignores every activation")
    func ignoresWhenTheToggleIsOff() {
        #expect(decision(finder, showsOnActivation: false) == .ignore)
        #expect(decision(own, showsOnActivation: false) == .ignore)
    }

    @Test("gestures not running ignore every activation", arguments: [
        GestureInputStatus.inactive, .paused, .permissionMissing, .unavailable,
    ])
    func ignoresUnlessRunning(_ status: GestureInputStatus) {
        #expect(decision(finder, status: status) == .ignore)
        #expect(decision(own, status: status) == .ignore)
    }

    private func decision(
        _ bundleIdentifier: String?,
        ownBundleIdentifier: String? = "com.paulp143.gesto",
        showsOnActivation: Bool = true,
        status: GestureInputStatus = .running
    ) -> HelpBarActivationDecision {
        HelpBarActivationPolicy.decision(
            forActivatedBundleIdentifier: bundleIdentifier,
            ownBundleIdentifier: ownBundleIdentifier,
            showsOnActivation: showsOnActivation,
            status: status
        )
    }
}
