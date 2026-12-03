import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

@MainActor
@Suite("UpdateSettingPresenter")
struct UpdateSettingPresenterTests {
    private func settings(_ checks: Bool) -> GestoSettings {
        var settings = GestoSettings.default
        settings.checksForUpdates = checks
        return settings
    }

    @Test func presenterSendsOnlyChangesAndRepeatsOnReady() {
        var sent: [DaemonToAgent] = []
        let presenter = UpdateSettingPresenter(send: { sent.append($0) })
        presenter.apply(settings(false))
        presenter.apply(settings(false))
        #expect(sent == [.updateSetting(enabled: false)])
        presenter.apply(settings(true))
        presenter.apply(settings(true))
        #expect(sent == [.updateSetting(enabled: false), .updateSetting(enabled: true)])
        presenter.agentReady()
        #expect(sent.last == .updateSetting(enabled: true))
        #expect(sent.count == 3)
        presenter.apply(settings(true))
        #expect(sent.count == 3)
    }

    @Test func readyWithoutSettingsSendsOff() {
        var sent: [DaemonToAgent] = []
        let presenter = UpdateSettingPresenter(send: { sent.append($0) })
        presenter.agentReady()
        #expect(sent == [.updateSetting(enabled: false)])
    }
}
