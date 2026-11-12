import ServiceManagement
import Testing

@MainActor
@Suite("Launch at login")
struct LaunchAtLoginModelTests {
    @Test("starts disabled without querying the system")
    func startsDisabledWithoutQueryingSystem() {
        let service = FakeLoginItemService()
        service.status = .enabled
        let model = LaunchAtLoginModel(service: service)
        #expect(model.status == .disabled)
        #expect(!model.isEnabled)
    }

    @Test("refresh reads the system state")
    func refreshReadsSystemState() {
        let service = FakeLoginItemService()
        service.status = .enabled
        let model = LaunchAtLoginModel(service: service)
        model.refresh()
        #expect(model.isEnabled)
    }

    @Test("enabling registers")
    func enablingRegisters() {
        let service = FakeLoginItemService()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(service.registerCount == 1)
        #expect(model.status == .enabled)
        #expect(model.errorMessage == nil)
    }

    @Test("disabling unregisters")
    func disablingUnregisters() {
        let service = FakeLoginItemService()
        service.status = .enabled
        let model = LaunchAtLoginModel(service: service)
        model.refresh()
        model.isEnabled = false
        #expect(service.unregisterCount == 1)
        #expect(model.status == .disabled)
    }

    @Test("failed register shows an error and keeps the state")
    func failedRegisterShowsError() {
        let service = FakeLoginItemService()
        service.statusAfterRegister = .disabled
        service.registerError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(model.status == .disabled)
        #expect(model.errorMessage == LaunchAtLoginModel.failureMessage)
    }

    @Test("requires approval counts as on, without error")
    func requiresApprovalCountsAsOn() {
        let service = FakeLoginItemService()
        service.statusAfterRegister = .requiresApproval
        service.registerError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(model.isEnabled)
        #expect(model.needsApproval)
        #expect(model.errorMessage == nil)
    }

    @Test("no call when already in the requested state")
    func noOpWhenAlreadyInRequestedState() {
        let service = FakeLoginItemService()
        service.status = .enabled
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(service.registerCount == 0)
        #expect(model.isEnabled)
    }

    @Test("next successful change clears the error")
    func nextSuccessfulChangeClearsError() {
        let service = FakeLoginItemService()
        service.statusAfterRegister = .disabled
        service.registerError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        service.statusAfterRegister = .enabled
        service.registerError = nil
        model.isEnabled = true
        #expect(model.errorMessage == nil)
        #expect(model.isEnabled)
    }

    @Test("opening system settings forwards")
    func openSystemSettingsForwards() {
        let service = FakeLoginItemService()
        LaunchAtLoginModel(service: service).openSystemSettings()
        #expect(service.openCount == 1)
    }

    @Test("maps SMAppService status", arguments: [
        (SMAppService.Status.enabled, LoginItemStatus.enabled),
        (SMAppService.Status.requiresApproval, LoginItemStatus.requiresApproval),
        (SMAppService.Status.notRegistered, LoginItemStatus.disabled),
        (SMAppService.Status.notFound, LoginItemStatus.disabled),
    ])
    func mapsSMAppServiceStatus(_ system: SMAppService.Status, _ expected: LoginItemStatus) {
        #expect(SMAppServiceLoginItem.status(for: system) == expected)
    }
}
