import Testing
@testable import GestoAgentProtocol

/// The update messages between the agent, the update helper and the settings window (issue #207).
@Suite("UpdateWireFormat")
struct UpdateWireFormatTests {
    static let commands: [UpdateCommand] = [
        .setEnabled(true), .setEnabled(false), .checkAtLaunch, .checkNow, .install, .confirm, .cancel,
    ]

    static let checks: [UpdateStatusMessage.Check] = [
        .idle, .checking, .available(version: "1.2.3", installable: true), .available(version: "10.20.30", installable: false),
        .upToDate(version: "0.0.6"), .noPublishedRelease,
    ] + UpdateStatusMessage.CheckFailure.allCases.map { .failed($0) }

    static let installs: [UpdateStatusMessage.Install] = [
        .idle, .downloading(received: 0, total: 0), .downloading(received: 1024, total: 44_138_620), .verifying,
        .awaitingConfirmation(version: "1.2.3"), .installing,
    ] + UpdateStatusMessage.InstallFailure.allCases.map { .failed($0) }

    static let statuses: [UpdateStatusMessage] = [UpdateStatusMessage.initial]
        + checks.map { UpdateStatusMessage(check: $0, install: .idle, blocker: .none, isDebianPackage: false) }
        + installs.map { UpdateStatusMessage(check: .idle, install: $0, blocker: .none, isDebianPackage: false) }
        + UpdateStatusMessage.Blocker.allCases.map {
            UpdateStatusMessage(
                check: .available(version: "1.2.3", installable: false), install: .idle,
                blocker: $0, isDebianPackage: $0 == .systemManaged
            )
        }

    private static func line(_ encoded: String) -> Substring {
        #expect(encoded.hasSuffix("\n"))
        return Substring(encoded.dropLast())
    }

    @Test("the initial status is idle without a blocker")
    func initialStatus() {
        #expect(UpdateStatusMessage.initial == UpdateStatusMessage(check: .idle, install: .idle, blocker: .none, isDebianPackage: false))
    }

    @Test(arguments: commands)
    func everyCommandRoundTrips(command: UpdateCommand) {
        #expect(UpdateWireFormat.decodeCommand(Self.line(UpdateWireFormat.encode(command))) == command)
    }

    @Test(arguments: statuses)
    func everyStatusRoundTrips(status: UpdateStatusMessage) {
        let encoded = UpdateWireFormat.encode(UpdateEvent.status(status))
        #expect(UpdateWireFormat.decodeEvent(Self.line(encoded)) == .status(status))
    }

    @Test func restartRequestedRoundTrips() {
        let encoded = UpdateWireFormat.encode(UpdateEvent.restartRequested)
        #expect(encoded == "update-restart\n")
        #expect(UpdateWireFormat.decodeEvent(Self.line(encoded)) == .restartRequested)
    }

    @Test(arguments: statuses)
    func aStatusIsExactlyOneLineOfNineFields(status: UpdateStatusMessage) {
        let encoded = UpdateWireFormat.encode(UpdateEvent.status(status))
        #expect(encoded.filter { $0 == "\n" }.count == 1)
        #expect(Self.line(encoded).split(separator: "\t", omittingEmptySubsequences: false).count == 9)
    }

    @Test func aStatusHasTheDocumentedFields() {
        let status = UpdateStatusMessage(
            check: .available(version: "1.2.3", installable: true),
            install: .downloading(received: 5, total: 10),
            blocker: .none, isDebianPackage: false
        )
        #expect(UpdateWireFormat.encode(UpdateEvent.status(status)) == "update-status\tavailable\t1.2.3\t1\tdownloading\t5\t10\tnone\t0\n")
        #expect(UpdateWireFormat.encode(UpdateEvent.status(.initial)) == "update-status\tidle\t\t\tidle\t\t\tnone\t0\n")
    }

    @Test("commands have the documented lines", arguments: [
        (UpdateCommand.setEnabled(true), "update-cmd\tset-enabled\t1\n"),
        (UpdateCommand.setEnabled(false), "update-cmd\tset-enabled\t0\n"),
        (UpdateCommand.checkAtLaunch, "update-cmd\tcheck-at-launch\n"),
        (UpdateCommand.checkNow, "update-cmd\tcheck-now\n"),
        (UpdateCommand.install, "update-cmd\tinstall\n"),
        (UpdateCommand.confirm, "update-cmd\tconfirm\n"),
        (UpdateCommand.cancel, "update-cmd\tcancel\n"),
    ])
    func commandLines(command: UpdateCommand, expected: String) {
        #expect(UpdateWireFormat.encode(command) == expected)
    }

    // MARK: damaged lines are dropped

    @Test(arguments: [
        "update-status\tavailable\tv1.2.3\t1\tidle\t\t\tnone\t0",
        "update-status\tavailable\t1.2\t1\tidle\t\t\tnone\t0",
        "update-status\tavailable\t1.2.3.4\t1\tidle\t\t\tnone\t0",
        "update-status\tavailable\ta.b.c\t1\tidle\t\t\tnone\t0",
        "update-status\tavailable\t\t1\tidle\t\t\tnone\t0",
        "update-status\tavailable\t1..3\t1\tidle\t\t\tnone\t0",
        "update-status\tavailable\t-1.2.3\t1\tidle\t\t\tnone\t0",
        "update-status\tup-to-date\t1.2.x\t\tidle\t\t\tnone\t0",
        "update-status\tidle\t\t\tawaiting\t1.2\t\tnone\t0",
    ])
    func malformedVersionsAreDropped(line: String) {
        #expect(UpdateWireFormat.decodeEvent(Substring(line)) == nil)
    }

    @Test(arguments: [
        "update-status",
        "update-status\tidle\t\t\tidle\t\t\tnone",
        "update-status\tidle\t\t\tidle\t\t\tnone\t0\textra",
        "update-status\tidle\t\tidle\t\t\tnone\t0",
    ])
    func wrongFieldCountsAreDropped(line: String) {
        #expect(UpdateWireFormat.decodeEvent(Substring(line)) == nil)
    }

    @Test(arguments: [
        "update-status\tbogus\t\t\tidle\t\t\tnone\t0",
        "update-status\tidle\t\t\tbogus\t\t\tnone\t0",
        "update-status\tfailed\tbogus\t\tidle\t\t\tnone\t0",
        "update-status\tidle\t\t\tfailed\tbogus\t\tnone\t0",
        "update-status\tidle\t\t\tidle\t\t\tbogus\t0",
        "update-status\tidle\t\t\tidle\t\t\tnone\t2",
        "update-status\tidle\t\t\tidle\t\t\tnone\t",
        "update-status\tavailable\t1.2.3\t2\tidle\t\t\tnone\t0",
        "update-status\tidle\t\t\tdownloading\t-1\t5\tnone\t0",
        "update-status\tidle\t\t\tdownloading\t5\tabc\tnone\t0",
        "update-status\tidle\t\t\tdownloading\t\t\tnone\t0",
        "update-restart\textra",
        "update-bogus",
        "",
    ])
    func unknownKindsAndValuesAreDropped(line: String) {
        #expect(UpdateWireFormat.decodeEvent(Substring(line)) == nil)
    }

    @Test(arguments: [
        "update-cmd", "update-cmd\tbogus", "update-cmd\tinstall\textra", "update-cmd\tset-enabled", "update-cmd\tset-enabled\t2",
        "update-cmd\tset-enabled\t1\textra", "update-cmd\tcheck-now\textra", "install", "",
    ])
    func malformedCommandsAreDropped(line: String) {
        #expect(UpdateWireFormat.decodeCommand(Substring(line)) == nil)
    }

    @Test func commandsAndEventsAreNotMixedUp() {
        #expect(UpdateWireFormat.decodeCommand("update-restart") == nil)
        #expect(UpdateWireFormat.decodeEvent("update-cmd\tinstall") == nil)
    }
}
