import GestoCore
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

    @Test("failed unregister shows an error and stays on")
    func failedUnregisterShowsErrorAndStaysOn() {
        let service = FakeLoginItemService()
        service.status = .enabled
        service.statusAfterUnregister = .enabled
        service.unregisterError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.refresh()
        model.isEnabled = false
        #expect(service.unregisterCount == 1)
        #expect(model.isEnabled)
        #expect(model.errorMessage == LaunchAtLoginModel.failureMessage)
    }

    @Test("the setter reads the system state instead of trusting the cache")
    func setterUsesFreshSystemState() {
        let enabledExternally = FakeLoginItemService()
        let first = LaunchAtLoginModel(service: enabledExternally)
        first.refresh()
        enabledExternally.status = .enabled
        first.isEnabled = true
        #expect(enabledExternally.registerCount == 0)
        #expect(first.isEnabled)

        let disabledExternally = FakeLoginItemService()
        disabledExternally.status = .enabled
        let second = LaunchAtLoginModel(service: disabledExternally)
        second.refresh()
        disabledExternally.status = .disabled
        second.isEnabled = false
        #expect(disabledExternally.unregisterCount == 0)
        #expect(!second.isEnabled)
    }

    @Test("disabling while approval is pending unregisters")
    func disablingWhileRequiresApprovalUnregisters() {
        let service = FakeLoginItemService()
        service.status = .requiresApproval
        let model = LaunchAtLoginModel(service: service)
        model.refresh()
        model.isEnabled = false
        #expect(service.unregisterCount == 1)
        #expect(!model.isEnabled)
    }

    @Test("a benign error that still reaches the requested state shows no message")
    func benignErrorWithRequestedStateShowsNoMessage() {
        let service = FakeLoginItemService()
        service.statusAfterRegister = .enabled
        service.registerError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(model.isEnabled)
        #expect(model.errorMessage == nil)
    }

    @Test("refresh clears the error when the system state changed")
    func refreshClearsErrorWhenStateChanged() {
        let service = FakeLoginItemService()
        service.statusAfterRegister = .disabled
        service.registerError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(model.errorMessage != nil)
        service.status = .enabled
        model.refresh()
        #expect(model.errorMessage == nil)
        #expect(model.isEnabled)
    }

    @Test("refresh keeps the error while the system state is unchanged")
    func refreshKeepsErrorWhileStateIsUnchanged() {
        let service = FakeLoginItemService()
        service.statusAfterRegister = .disabled
        service.registerError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        model.refresh()
        #expect(model.errorMessage == LaunchAtLoginModel.failureMessage)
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

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(LaunchAtLoginModel.failureMessage == "Launching at login could not be changed.")
        }
    }
}
