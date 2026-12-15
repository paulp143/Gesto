import AppKit
import Foundation
import GestoCore
import Testing

/// The UI mirror of the update install (issue #196): when installing is offered, what happens on a click, and
/// the German texts. The logic behind it is covered by `UpdateInstallControllerTests` in GestoCore.
@Suite("Update install model")
@MainActor
struct UpdateInstallModelTests {
    private let newer = ReleaseVersion(major: 0, minor: 3, patch: 0)!
    private let pageURL = URL(string: "https://github.com/paulp143/Gesto/releases/tag/v0.3.0")!

    private func release(archive: ReleaseAsset? = ReleaseAsset(id: 13, size: 2_500_000)) -> ReleaseInfo {
        ReleaseInfo(version: newer, pageURL: pageURL, installArchive: archive)
    }

    // MARK: when installing is offered

    @Test("installing is offered for a release with an archive and no blocker")
    func canInstall() {
        let rig = makeTestInstallRig()
        #expect(rig.model.canInstall(release()))
    }

    @Test("installing is not offered without an archive")
    func cannotInstallWithoutArchive() {
        let rig = makeTestInstallRig()
        #expect(!rig.model.canInstall(release(archive: nil)))
    }

    @Test("installing is not offered when this copy cannot replace itself", arguments: [
        UpdateInstallBlocker.notReleaseSigned, .translocated, .readOnlyVolume, .folderNotWritable, .systemManaged,
    ])
    func cannotInstallWithBlocker(blocker: UpdateInstallBlocker) {
        let rig = makeTestInstallRig(blocker: blocker)
        #expect(!rig.model.canInstall(release()))
    }

    @Test("the blocker is asked once, however often the views ask")
    func blockerIsCached() {
        let rig = makeTestInstallRig()
        for _ in 0..<5 { _ = rig.model.canInstall(release()) }
        #expect(rig.installer.blockerCalls == 1)
    }

    // MARK: click

    @Test("a blocked copy opens the release page and downloads nothing")
    func blockedOpensThePage() async {
        let rig = makeTestInstallRig(blocker: .translocated)
        await rig.model.install(release())
        #expect(rig.opened.urls == [pageURL])
        #expect(rig.downloader.callCount == 0)
        #expect(rig.model.state == .idle)
    }

    @Test("a release without an archive opens the release page")
    func noArchiveOpensThePage() async {
        let rig = makeTestInstallRig()
        await rig.model.install(release(archive: nil))
        #expect(rig.opened.urls == [pageURL])
        #expect(rig.downloader.callCount == 0)
    }

    @Test("a confirmed install replaces the app and quits")
    func confirmedInstall() async {
        let rig = makeTestInstallRig(confirm: true)
        defer { rig.installer.cleanup() }
        await rig.model.install(release())
        #expect(rig.confirmations.asked == [newer])
        #expect(rig.installer.installs.count == 1)
        #expect(rig.installer.installs.first?.version == newer)
        #expect(rig.terminations.count == 1)
        #expect(rig.opened.urls.isEmpty)
        #expect(rig.model.state == .installing)
    }

    @Test("a declined install goes back to idle and removes what was downloaded")
    func declinedInstall() async {
        let rig = makeTestInstallRig(confirm: false)
        defer { rig.installer.cleanup() }
        await rig.model.install(release())
        #expect(rig.confirmations.asked == [newer])
        #expect(rig.installer.installs.isEmpty)
        #expect(rig.terminations.count == 0)
        #expect(rig.model.state == .idle)
        #expect(rig.installer.discarded.count == 1)
    }

    @Test("a failed download is shown and asks nothing")
    func failedDownload() async {
        let rig = makeTestInstallRig(downloadFailure: .network)
        defer { rig.installer.cleanup() }
        await rig.model.install(release())
        #expect(rig.model.state == .failed(.network))
        #expect(rig.confirmations.asked.isEmpty)
        #expect(rig.terminations.count == 0)
    }

    @Test("a failed verification is shown and asks nothing")
    func failedVerification() async {
        let rig = makeTestInstallRig(verifyFailure: .signatureInvalid)
        defer { rig.installer.cleanup() }
        await rig.model.install(release())
        #expect(rig.model.state == .failed(.signatureInvalid))
        #expect(rig.confirmations.asked.isEmpty)
    }

    @Test("a failed replace is shown and does not quit")
    func failedInstall() async {
        let rig = makeTestInstallRig(installFailure: .installFailed)
        defer { rig.installer.cleanup() }
        await rig.model.install(release())
        #expect(rig.model.state == .failed(.installFailed))
        #expect(rig.terminations.count == 0)
    }

    @Test("with the setting off a click does nothing")
    func settingOff() async {
        let rig = makeTestInstallRig(enabled: false)
        await rig.model.install(release())
        #expect(rig.downloader.callCount == 0)
        #expect(rig.confirmations.asked.isEmpty)
        #expect(rig.model.state == .idle)
    }

    @Test("cancel clears a failure, and the setting off does too")
    func cancelAndSettingClearAFailure() async {
        let rig = makeTestInstallRig(downloadFailure: .network)
        defer { rig.installer.cleanup() }
        await rig.model.install(release())
        #expect(rig.model.state == .failed(.network))
        rig.model.cancel()
        #expect(rig.model.state == .idle)
        await rig.model.install(release())
        #expect(rig.model.state == .failed(.network))
        rig.model.settingDidChange(isEnabled: true)
        #expect(rig.model.state == .failed(.network))
        rig.model.settingDidChange(isEnabled: false)
        #expect(rig.model.state == .idle)
    }

    @Test("isBusy follows the state")
    func busy() async {
        let rig = makeTestInstallRig(downloadFailure: .network)
        defer { rig.installer.cleanup() }
        #expect(!rig.model.isBusy)
        await rig.model.install(release())
        #expect(!rig.model.isBusy)
    }

    // MARK: the production gate

    @Test("the production model downloads nothing while the update setting is off")
    func productionGateBlocksTheDownload() async {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        settings.checksForUpdates = false
        let downloader = ImmediateUpdateDownloader()
        let installer = RecordingUpdateInstaller()
        defer { installer.cleanup() }
        let model = UpdateInstallModel.live(
            settings: settings, currentVersion: ReleaseVersion(major: 0, minor: 2, patch: 0), appVersion: "0.2.0",
            downloader: downloader, installer: installer
        )

        await model.install(release())
        #expect(downloader.callCount == 0, "no network access with the setting off")
        #expect(model.state == .idle)

        // The same model loads once the setting is on. (The real verifier then refuses the empty download.)
        settings.checksForUpdates = true
        await model.install(release())
        #expect(downloader.callCount == 1)
        #expect(model.state == .failed(.invalidArchive))
    }

    // MARK: what the views show

    @Test("an update that can be installed offers the install button and no error")
    func presentationOffersInstalling() {
        let rig = makeTestInstallRig()
        #expect(rig.model.presentation(for: release()) == .offer(canInstall: true, failure: nil))
    }

    @Test("without an archive, or when blocked, only the release page is offered")
    func presentationOffersOnlyThePage() {
        #expect(makeTestInstallRig().model.presentation(for: release(archive: nil)) == .offer(canInstall: false, failure: nil))
        #expect(makeTestInstallRig(blocker: .readOnlyVolume).model.presentation(for: release())
            == .offer(canInstall: false, failure: nil))
    }

    @Test("a failed install is offered again, with its error")
    func presentationShowsTheFailure() async {
        let rig = makeTestInstallRig(downloadFailure: .network)
        defer { rig.installer.cleanup() }
        await rig.model.install(release())
        #expect(rig.model.presentation(for: release())
            == .offer(canInstall: true, failure: "Das Update konnte nicht geladen werden. Später erneut versuchen."))
    }

    @Test("a running download shows progress and can be cancelled")
    func presentationShowsProgress() async {
        let rig = makeBusyInstallRig()
        defer { rig.installer.cleanup() }
        let info = release()
        let task = Task { await rig.model.install(info) }
        for _ in 0..<2000 where !rig.model.isBusy { await Task.yield() }
        #expect(rig.model.presentation(for: info)
            == .progress(text: "Lädt das Update … 0 %", fraction: 0, canCancel: true))
        rig.model.cancel()
        await task.value
        #expect(rig.model.presentation(for: info) == .offer(canInstall: true, failure: nil))
    }

    @Test("the progress of each busy state: text, bar and whether Abbrechen works")
    func presentationOfEachBusyState() {
        let version = newer
        let table: [(UpdateInstallState, UpdateInstallPresentation)] = [
            (.verifying, .progress(text: "Prüft das Update …", fraction: nil, canCancel: true)),
            (.awaitingConfirmation(version), .progress(text: "Update geprüft, wartet auf Bestätigung.", fraction: nil, canCancel: true)),
            // The swap cannot be interrupted halfway, so there is nothing to cancel.
            (.installing, .progress(text: "Installiert das Update …", fraction: nil, canCancel: false)),
        ]
        for (state, expected) in table {
            #expect(UpdateInstallModel.presentation(for: state, canInstall: true) == expected, "\(state)")
        }
        // The same function decides for a state that is not busy: offer, with the failure if there is one.
        #expect(UpdateInstallModel.presentation(for: .idle, canInstall: false) == .offer(canInstall: false, failure: nil))
        #expect(UpdateInstallModel.presentation(for: .failed(.installFailed), canInstall: true)
            == .offer(canInstall: true, failure: "Gesto konnte nicht ersetzt werden. Die bisherige Version bleibt."))
    }

    // MARK: texts

    @Test("every state has the planned status text")
    func statusTexts() {
        let progress = UpdateDownloadProgress(receivedBytes: 420, totalBytes: 1000)
        let table: [(UpdateInstallState, String?)] = [
            (.idle, nil),
            (.downloading(progress), "Lädt das Update … 42 %"),
            (.downloading(UpdateDownloadProgress(receivedBytes: 0, totalBytes: 0)), "Lädt das Update … 0 %"),
            (.verifying, "Prüft das Update …"),
            (.awaitingConfirmation(newer), "Update geprüft, wartet auf Bestätigung."),
            (.installing, "Installiert das Update …"),
            (.failed(.network), "Das Update konnte nicht geladen werden. Später erneut versuchen."),
            (.failed(.unexpectedResponse), "GitHub hat das Update nicht wie erwartet geliefert."),
            (.failed(.tooLarge), "Das Update ist größer als angekündigt und wurde verworfen."),
            (.failed(.invalidArchive), "Das Update-Paket ist beschädigt und wurde verworfen."),
            (.failed(.signatureInvalid), "Die Signatur des Updates passt nicht zu Gesto. Es wurde nicht installiert."),
            (.failed(.versionMismatch), "Die Version im Update passt nicht. Es wurde nicht installiert."),
            (.failed(.installFailed), "Gesto konnte nicht ersetzt werden. Die bisherige Version bleibt."),
            (.failed(.storageFailed), "Das Update konnte nicht gespeichert werden. Ist genug Speicherplatz frei?"),
        ]
        for (state, text) in table {
            #expect(UpdateInstallModel.statusText(for: state) == text, "status text of \(state)")
        }
    }

    @Test("the progress bar has a value only while downloading")
    func progressFraction() {
        #expect(UpdateInstallModel.progressFraction(for: .downloading(UpdateDownloadProgress(receivedBytes: 1, totalBytes: 4))) == 0.25)
        #expect(UpdateInstallModel.progressFraction(for: .verifying) == nil)
        #expect(UpdateInstallModel.progressFraction(for: .idle) == nil)
        #expect(UpdateInstallModel.progressFraction(for: .failed(.network)) == nil)
    }

    @Test("the status menu texts")
    func menuTexts() {
        #expect(UpdateInstallModel.menuInstallTitle(for: release()) == "Update installieren: Gesto 0.3.0 …")
        #expect(UpdateInstallModel.menuCancelTitle == "Update abbrechen")
        let progress = UpdateDownloadProgress(receivedBytes: 420, totalBytes: 1000)
        #expect(UpdateInstallModel.menuProgressTitle(for: .downloading(progress)) == "Update wird geladen … 42 %")
        #expect(UpdateInstallModel.menuProgressTitle(for: .verifying) == "Update wird geprüft …")
        #expect(UpdateInstallModel.menuProgressTitle(for: .awaitingConfirmation(newer)) == "Update wartet auf Bestätigung")
        #expect(UpdateInstallModel.menuProgressTitle(for: .installing) == "Update wird installiert …")
        #expect(UpdateInstallModel.menuProgressTitle(for: .idle) == nil)
        #expect(UpdateInstallModel.menuProgressTitle(for: .failed(.network)) == nil)
    }

    @Test("a failure shows in the menu, nothing else does")
    func menuFailureText() {
        #expect(UpdateInstallModel.menuFailureTitle(for: .failed(.network))
            == "Das Update konnte nicht geladen werden. Später erneut versuchen.")
        #expect(UpdateInstallModel.menuFailureTitle(for: .idle) == nil)
        #expect(UpdateInstallModel.menuFailureTitle(for: .verifying) == nil)
        #expect(UpdateInstallModel.menuFailureTitle(for: .installing) == nil)
    }

    @Test("the button and dialog texts")
    func buttonTexts() {
        #expect(UpdateInstallModel.installTitle == "Jetzt installieren")
        #expect(UpdateInstallModel.cancelTitle == "Abbrechen")
        #expect(UpdateInstallModel.progressRowTitle == "Update")
        #expect(UpdateInstallModel.confirmTitle(for: newer) == "Gesto 0.3.0 installieren?")
        #expect(UpdateInstallModel.confirmMessage == "Gesto wird beendet und neu gestartet.")
        #expect(UpdateInstallModel.confirmButton == "Installieren und neu starten")
    }

    // MARK: dialog

    @Test("the dialog names the version, offers the install first and floats above other apps")
    func confirmationAlert() {
        let alert = UpdateInstallModel.makeConfirmationAlert(for: newer)
        #expect(alert.messageText == "Gesto 0.3.0 installieren?")
        #expect(alert.informativeText == "Gesto wird beendet und neu gestartet.")
        #expect(alert.buttons.map(\.title) == ["Installieren und neu starten", "Abbrechen"])
        // Gesto is a menu-bar app; activating it is only a request, so the dialog must not stay behind.
        #expect(alert.window.level == .floating)
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(UpdateInstallModel.installTitle == "Install Now")
            #expect(UpdateInstallModel.confirmButton == "Install and Restart")
            #expect(UpdateInstallModel.confirmMessage == "Gesto will quit and restart.")
            #expect(UpdateInstallModel.statusText(for: .verifying) == "Verifying the update …")
        }
    }
}
