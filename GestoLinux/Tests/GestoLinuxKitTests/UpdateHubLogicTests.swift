import GestoAgentProtocol
import Testing
@testable import GestoLinuxKit

@Suite("UpdateHubLogic")
struct UpdateHubLogicTests {
    private func status(
        check: UpdateStatusMessage.Check = .idle,
        install: UpdateStatusMessage.Install = .idle,
        blocker: UpdateStatusMessage.Blocker = .none,
        isDebianPackage: Bool = false
    ) -> UpdateStatusMessage {
        UpdateStatusMessage(check: check, install: install, blocker: blocker, isDebianPackage: isDebianPackage)
    }

    private func enabledHub() -> UpdateHubLogic {
        var hub = UpdateHubLogic()
        _ = hub.settingChanged(isEnabled: true)
        return hub
    }

    @Test func theFirstEnableSpawnsALaunchCheckOnce() {
        var hub = UpdateHubLogic()
        #expect(hub.settingChanged(isEnabled: true) == [.spawnHelper(initial: [.setEnabled(true), .checkAtLaunch])])
        #expect(hub.isEnabled)
        #expect(hub.isHelperRunning)
        #expect(hub.settingChanged(isEnabled: true).isEmpty)
    }

    @Test func offAtTheStartDoesNothing() {
        var hub = UpdateHubLogic()
        #expect(hub.settingChanged(isEnabled: false).isEmpty)
    }

    @Test func reEnablingDoesNotRepeatTheLaunchCheck() {
        var hub = enabledHub()
        _ = hub.settingChanged(isEnabled: false)
        #expect(hub.settingChanged(isEnabled: true).isEmpty)
        #expect(hub.isEnabled)
        #expect(!hub.isHelperRunning)
    }

    @Test func disableStopsTheHelperAndClearsTheTray() {
        var hub = enabledHub()
        _ = hub.helperSent(.status(status(check: .available(version: "0.1.2", installable: false), blocker: .systemManaged, isDebianPackage: true)))
        let actions = hub.settingChanged(isEnabled: false)
        let cleared = status(blocker: .systemManaged, isDebianPackage: true)
        #expect(actions == [.stopHelper, .broadcast(cleared), .setTrayLabel(nil)])
        #expect(hub.status == cleared)
        #expect(!hub.isHelperRunning)
    }

    @Test func disableWithoutHelperOnlyResets() {
        var hub = enabledHub()
        _ = hub.helperExited(status: 0, sentAnyStatus: true)
        #expect(hub.settingChanged(isEnabled: false) == [.broadcast(.initial), .setTrayLabel(nil)])
    }

    @Test func commandsWhileDisabledAreIgnored() {
        var hub = UpdateHubLogic()
        for command in [UpdateCommand.checkNow, .install, .confirm, .cancel] {
            #expect(hub.clientSent(command).isEmpty)
        }
        #expect(!hub.isHelperRunning)
    }

    @Test func clientsCannotSendSetEnabledOrCheckAtLaunch() {
        var hub = enabledHub()
        _ = hub.helperExited(status: 0, sentAnyStatus: true)
        #expect(hub.clientSent(.setEnabled(true)).isEmpty)
        #expect(hub.clientSent(.setEnabled(false)).isEmpty)
        #expect(hub.clientSent(.checkAtLaunch).isEmpty)
        #expect(!hub.isHelperRunning)
    }

    @Test func aCommandWithoutHelperSpawnsIt() {
        var hub = enabledHub()
        _ = hub.helperExited(status: 0, sentAnyStatus: true)
        #expect(hub.clientSent(.checkNow) == [.spawnHelper(initial: [.setEnabled(true), .checkNow])])
        #expect(hub.isHelperRunning)
    }

    @Test func aCommandWithHelperIsPassedOn() {
        var hub = enabledHub()
        #expect(hub.clientSent(.install) == [.sendToHelper(.install)])
        #expect(hub.clientSent(.cancel) == [.sendToHelper(.cancel)])
    }

    @Test func cancelWithoutHelperDismissesAFailure() {
        var hub = enabledHub()
        _ = hub.helperSent(.status(status(check: .failed(.network), install: .failed(.signatureInvalid), blocker: .none)))
        _ = hub.helperExited(status: 0, sentAnyStatus: true)
        #expect(hub.clientSent(.cancel) == [.broadcast(.initial)])
        #expect(hub.clientSent(.cancel).isEmpty)
        #expect(!hub.isHelperRunning)
    }

    @Test func aHelperStatusIsCachedBroadcastAndShownInTheTray() {
        var hub = enabledHub()
        let available = status(check: .available(version: "0.1.2", installable: true))
        #expect(hub.helperSent(.status(available)) == [.broadcast(available), .setTrayLabel("Update verfügbar: Gesto 0.1.2 …")])
        #expect(hub.status == available)
        #expect(hub.helperSent(.status(status())) == [.broadcast(status()), .setTrayLabel(nil)])
    }

    @Test func restartRequestedQuitsGesto() {
        var hub = enabledHub()
        #expect(hub.helperSent(.restartRequested) == [.quitGesto])
    }

    @Test func aHelperThatExitsWithoutStatusIsUnavailable() {
        var hub = enabledHub()
        let failed = status(check: .failed(.helperUnavailable))
        #expect(hub.helperExited(status: 127, sentAnyStatus: false) == [.broadcast(failed), .setTrayLabel(nil)])
        #expect(hub.status == failed)
        #expect(!hub.isHelperRunning)
    }

    @Test func aHelperThatCouldNotStartIsUnavailable() {
        var hub = enabledHub()
        #expect(hub.helperSpawnFailed() == [.broadcast(status(check: .failed(.helperUnavailable))), .setTrayLabel(nil)])
        #expect(!hub.isHelperRunning)
    }

    @Test func aHelperThatExitsDuringInstallEndsIdle() {
        var hub = enabledHub()
        let available = UpdateStatusMessage.Check.available(version: "0.1.2", installable: true)
        _ = hub.helperSent(.status(status(check: available, install: .downloading(received: 1, total: 2))))
        let actions = hub.helperExited(status: 1, sentAnyStatus: true)
        #expect(actions == [.broadcast(status(check: available)), .setTrayLabel("Update verfügbar: Gesto 0.1.2 …")])
        #expect(hub.status.install == .idle)
    }

    @Test func aHelperThatExitsWhileCheckingEndsIdle() {
        var hub = enabledHub()
        _ = hub.helperSent(.status(status(check: .checking)))
        _ = hub.helperExited(status: 1, sentAnyStatus: true)
        #expect(hub.status.check == .idle)
    }

    @Test func aCleanExitAfterAResultChangesNothing() {
        var hub = enabledHub()
        _ = hub.helperSent(.status(status(check: .upToDate(version: "0.1.2"))))
        #expect(hub.helperExited(status: 0, sentAnyStatus: true).isEmpty)
        #expect(hub.status.check == .upToDate(version: "0.1.2"))
    }

    @Test func theExitOfAStoppedHelperIsIgnored() {
        var hub = enabledHub()
        _ = hub.settingChanged(isEnabled: false)
        #expect(hub.helperExited(status: 15, sentAnyStatus: false).isEmpty)
        #expect(hub.status == .initial)
    }

    @Test func aCommandThatFoundItsHelperGoneStartsANewOne() {
        var logic = UpdateHubLogic()
        _ = logic.settingChanged(isEnabled: true)
        _ = logic.helperExited(status: 0, sentAnyStatus: true)
        _ = logic.clientSent(.checkNow)
        #expect(logic.isHelperRunning)
        let actions = logic.helperRejected(.install)
        #expect(actions == [.spawnHelper(initial: [.setEnabled(true), .install])])
        #expect(logic.isHelperRunning)
    }

    @Test func aRejectedCancelDismissesInsteadOfSpawning() {
        var logic = UpdateHubLogic()
        _ = logic.settingChanged(isEnabled: true)
        _ = logic.helperExited(status: 0, sentAnyStatus: true)
        #expect(logic.helperRejected(.cancel).contains { if case .spawnHelper = $0 { true } else { false } } == false)
        #expect(!logic.isHelperRunning)
    }

    @Test func aRejectedCommandWithTheSettingOffDoesNothing() {
        var logic = UpdateHubLogic()
        #expect(logic.helperRejected(.install).isEmpty)
        #expect(!logic.isHelperRunning)
    }
}
