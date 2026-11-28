import GestoCore
import Testing
@testable import GestoLinuxKit

@MainActor
@Suite("LinuxInputPermission")
struct LinuxInputPermissionTests {
    /// Fake hook that counts `start()` calls.
    private final class FakeSource: GestureInputSource {
        var isRunning = false
        var startCount = 0
        func start() throws(GestureInputError) {
            startCount += 1
            isRunning = true
        }
        func stop() { isRunning = false }
    }

    private final class Printed {
        var messages: [String] = []
    }

    private static func permission(uinput: Bool, devices: Bool, printed: Printed) -> LinuxInputPermission {
        LinuxInputPermission(
            probe: LinuxInputPermission.Probe(canWriteUInput: { uinput }, canReadAnyEventDevice: { devices }),
            printAdvice: { printed.messages.append($0) }
        )
    }

    @Test(arguments: [(true, true, true), (true, false, false), (false, true, false), (false, false, false)])
    func grantedRequiresBothProbes(uinput: Bool, devices: Bool, expected: Bool) {
        #expect(Self.permission(uinput: uinput, devices: devices, printed: Printed()).isGranted == expected)
    }

    @Test func requestGrantPrintsAdviceAndRecordsIt() {
        let printed = Printed()
        let permission = Self.permission(uinput: false, devices: false, printed: printed)
        #expect(!permission.hasRequestedGrant)
        permission.requestGrant()
        #expect(permission.hasRequestedGrant)
        #expect(printed.messages == [LinuxInputPermission.advice])
    }

    @Test func controllerRunsWhenGranted() {
        let source = FakeSource()
        let controller = GestureInputController(source: source, permission: Self.permission(uinput: true, devices: true, printed: Printed()))
        controller.activate()
        #expect(controller.status == .running)
        #expect(source.startCount == 1)
    }

    @Test func controllerReportsPermissionMissingAndNeverStartsTheSource() {
        let source = FakeSource()
        let printed = Printed()
        let controller = GestureInputController(source: source, permission: Self.permission(uinput: false, devices: true, printed: printed))
        controller.activate()
        #expect(controller.status == .permissionMissing)
        #expect(source.startCount == 0)
        #expect(printed.messages == [LinuxInputPermission.advice])
    }
}
