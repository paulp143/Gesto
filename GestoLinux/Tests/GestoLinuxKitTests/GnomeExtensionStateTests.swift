import Testing
@testable import GestoLinuxKit

/// The state of the GNOME Shell extension, one case per row of the table it is read from, top down.
@Suite("GNOME extension state")
struct GnomeExtensionStateTests {
    private func state(
        isGnomeSession: Bool = true, shellVersion: String? = "46.0", isInstalled: Bool = true,
        installedVersion: String? = "1.2.3", isEnabled: Bool = true,
        answer: GnomeExtensionFacts.Answer? = .extensionInfo(state: 1, version: "1.2.3")
    ) -> GnomeExtensionState {
        GnomeExtensionState.resolve(GnomeExtensionFacts(
            isGnomeSession: isGnomeSession, shellVersion: shellVersion, isInstalled: isInstalled,
            installedVersion: installedVersion, isEnabled: isEnabled, answer: answer
        ))
    }

    @Test func withoutAGnomeSessionNothingElseMatters() {
        #expect(state(isGnomeSession: false, shellVersion: "45.1", isInstalled: false) == .notGnome)
    }

    @Test(arguments: ["45.5", "47.0", "4.46", "466"])
    func anotherShellVersionIsUnsupported(version: String) {
        #expect(state(shellVersion: version, isInstalled: false) == .unsupported(version: version))
    }

    @Test(arguments: ["46", "46.0", "46.7", "46.beta"])
    func everyShell46IsSupported(version: String) {
        #expect(state(shellVersion: version) == .active)
    }

    @Test func withoutACopyOrNotEnabledItIsOff() {
        #expect(state(isInstalled: false) == .off)
        #expect(state(isEnabled: false) == .off)
        #expect(state(isEnabled: false, answer: nil) == .off)
    }

    @Test func aShellThatDoesNotKnowTheCopyYetNeedsANewLogin() {
        #expect(state(answer: .unknownExtension) == .needsRelogin)
    }

    @Test func aLoadedVersionThatDiffersFromTheCopyNeedsANewLogin() {
        #expect(state(answer: .extensionInfo(state: 1, version: "1.2.2")) == .needsRelogin)
        #expect(state(answer: .extensionInfo(state: 3, version: "1.2.2")) == .needsRelogin)
        #expect(state(answer: .extensionInfo(state: 1, version: nil)) == .needsRelogin)
        // A source install has no version on either side.
        #expect(state(installedVersion: nil, answer: .extensionInfo(state: 1, version: nil)) == .active)
    }

    @Test func stateOneIsActive() {
        #expect(state() == .active)
    }

    @Test(arguments: [3, 4])
    func errorAndOutOfDateHaveFailed(shellState: Int) {
        #expect(state(answer: .extensionInfo(state: shellState, version: "1.2.3")) == .failed)
    }

    @Test(arguments: [0, 2, 5, 6, 99])
    func everyOtherStateNeedsANewLogin(shellState: Int) {
        #expect(state(answer: .extensionInfo(state: shellState, version: "1.2.3")) == .needsRelogin)
    }

    @Test func noAnswerNeedsANewLogin() {
        #expect(state(answer: nil) == .needsRelogin)
        #expect(state(shellVersion: nil, answer: nil) == .needsRelogin)
    }
}
