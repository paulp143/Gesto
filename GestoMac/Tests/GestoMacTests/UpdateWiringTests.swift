import Foundation
import Testing

/// The launch check and the settings forward live in `AppDelegate`, the menu entry in `StatusMenu`; none
/// of them can run in the test bundle (no host app). These tests read the sources, the same way the
/// platform-independence test in GestoCore does, so deleting a call fails a test (issue #133).
@Suite("Update check wiring")
struct UpdateWiringTests {
    private func source(_ name: String) throws -> String {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // GestoMacTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // GestoMac
            .appendingPathComponent("Sources/GestoMac")
        return try String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8)
    }

    private func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    @Test("AppDelegate forwards settings changes to the update check exactly once")
    func appDelegateForwardsSettingsChanges() throws {
        let text = try source("AppDelegate.swift")
        #expect(count(of: "updateCheck.settingsDidChange(settings)", in: text) == 1)
    }

    @Test("AppDelegate starts the launch check exactly once")
    func appDelegateStartsLaunchCheckOnce() throws {
        let text = try source("AppDelegate.swift")
        #expect(count(of: "updateCheck.checkAtLaunch()", in: text) == 1)
    }

    @Test("AppDelegate builds the update check with the production wiring")
    func appDelegateUsesLiveWiring() throws {
        let text = try source("AppDelegate.swift")
        #expect(count(of: "UpdateCheckModel.live(settings: settingsModel", in: text) == 1)
    }

    @Test("both menu variants get the update check")
    func menuGetsUpdateCheckInBothVariants() throws {
        let text = try source("GestoApp.swift")
        #expect(count(of: "updateCheck: appDelegate.updateCheck", in: text) == 2)
        #expect(try source("StatusMenu.swift").contains("updateCheck.availableUpdate"))
    }

    @Test("the pane disables Jetzt prüfen through the tested predicate")
    func paneUsesTheDisabledPredicate() throws {
        #expect(try source("GeneralSettingsPane.swift").contains("UpdateCheckModel.checkNowDisabled("))
    }

    @Test("UpdateCheckModel builds the install model in one place and forwards the setting to it")
    func updateCheckModelOwnsTheInstall() throws {
        let text = try source("UpdateCheckModel.swift")
        #expect(count(of: "UpdateInstallModel.live(", in: text) == 1)
        #expect(count(of: "install.settingDidChange(isEnabled:", in: text) == 1)
    }

    @Test("the production install uses the release signature of the running app and quits from the main run loop")
    func productionInstallWiring() throws {
        let text = try source("UpdateInstallModel.swift")
        #expect(count(of: "RunningAppSigning.releaseRequirementText", in: text) == 2)
        #expect(count(of: "GitHubReleaseAssetDownloader(", in: text) == 1)
        #expect(count(of: "AppBundleInstaller(", in: text) == 1)
        #expect(count(of: "terminateApp: { AppTermination.terminateFromMainRunLoop() }", in: text) == 1)
        // Never `terminate` from inside the install task: it deadlocks with `.terminateLater` (issue #234).
        #expect(count(of: "NSApplication.shared.terminate(nil)", in: text) == 0)
        let termination = try source("AppTermination.swift")
        // The exact call line: the docstring of `terminateFromMainRunLoop` names the API once more.
        #expect(count(of: "performOnMainRunLoop { NSApplication.shared.terminate(nil) }", in: termination) == 1)
        #expect(count(of: "RunLoop.main.perform(inModes: [.common])", in: termination) == 1)
        // The production install is gated by the update setting (also proved by a test with this model).
        #expect(count(of: "settings?.checksForUpdates ?? false", in: text) == 1)
    }

    @Test("the status menu installs, shows progress and failures, and falls back to the release page")
    func statusMenuInstallWiring() throws {
        let text = try source("StatusMenu.swift")
        #expect(count(of: "install.install(release)", in: text) == 1)
        #expect(count(of: "UpdateInstallModel.menuInstallTitle(", in: text) == 1)
        #expect(count(of: "UpdateInstallModel.menuProgressTitle(", in: text) == 1)
        // What the menu shows (including the failure line) comes from the one decision both views share.
        #expect(count(of: "install.presentation(for: release)", in: text) == 1)
        #expect(count(of: "UpdateInstallModel.menuCancelTitle", in: text) == 1)
        #expect(count(of: "updateCheck.openReleasePage()", in: text) == 1)
    }

    @Test("the settings pane installs and keeps Jetzt prüfen off while an install is busy")
    func settingsPaneInstallWiring() throws {
        let text = try source("GeneralSettingsPane.swift")
        #expect(count(of: "install.presentation(for: release)", in: text) == 1)
        #expect(count(of: "UpdateInstallModel.installTitle", in: text) == 1)
        #expect(count(of: "install.install(release)", in: text) == 1)
        #expect(count(of: "installBusy:", in: text) == 1)
        #expect(count(of: "UpdateCheckModel.openPageTitle", in: text) == 1)
    }

    @Test("quitting Gesto stops an install that is still downloading or verifying")
    func quittingCancelsTheInstall() throws {
        let text = try source("AppDelegate.swift")
        let terminate = try #require(text.range(of: "func applicationWillTerminate"))
        let body = String(text[terminate.lowerBound...].prefix(1200))
        #expect(count(of: "updateCheck.install.cancel()", in: body) == 1)
        #expect(count(of: "updateCheck.install.cancel()", in: text) == 1)
    }
}
