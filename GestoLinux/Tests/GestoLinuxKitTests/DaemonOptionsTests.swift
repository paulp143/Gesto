import Testing
@testable import GestoLinuxKit

@Suite("DaemonOptions")
struct DaemonOptionsTests {
    @Test func defaults() throws {
        let options = try DaemonOptions(arguments: [])
        #expect(options == DaemonOptions())
        #expect(options.grabsDevices)
        // Issue #177: no value means "use the setting" (20 px = 80 counts); only --segment-length overrides it.
        #expect(options.segmentLength == nil)
        // The daemon runs for good, so the spike's 120 s dead-man timer is off by default.
        #expect(options.timeoutSeconds == 0)
        #expect(!options.printsActiveApp)
        #expect(options.startsAgent)
    }

    @Test func timeoutDefaultsToZero() throws {
        #expect(try DaemonOptions(arguments: []).timeoutSeconds == 0)
        #expect(try DaemonOptions(arguments: ["--timeout", "30"]).timeoutSeconds == 30)
    }

    @Test func printActiveApp() throws {
        #expect(try DaemonOptions(arguments: ["--print-active-app"]).printsActiveApp)
    }

    @Test func noAgent() throws {
        #expect(try DaemonOptions(arguments: ["--no-agent"]).startsAgent == false)
    }

    @Test func noGrab() throws {
        #expect(try DaemonOptions(arguments: ["--no-grab"]).grabsDevices == false)
    }

    @Test func segmentLength() throws {
        #expect(try DaemonOptions(arguments: ["--segment-length", "60"]).segmentLength == 60)
    }

    @Test func timeoutZeroDisablesIt() throws {
        #expect(try DaemonOptions(arguments: ["--timeout", "0"]).timeoutSeconds == 0)
    }

    @Test func missingValue() {
        #expect(throws: DaemonOptionsError.missingValue("--timeout")) { try DaemonOptions(arguments: ["--timeout"]) }
    }

    @Test func nonNumericValue() {
        #expect(throws: DaemonOptionsError.invalidValue(option: "--timeout", value: "soon")) {
            try DaemonOptions(arguments: ["--timeout", "soon"])
        }
    }

    // Issue #177: values outside 1...10000 are refused, so a huge value cannot overflow later (1e19 trapped in Int()).
    @Test(arguments: ["0", "-5", "nan", "inf", "0.5", "10001", "1e19"])
    func nonPositiveOrNonFiniteSegmentLengthIsInvalid(value: String) {
        #expect(throws: DaemonOptionsError.invalidValue(option: "--segment-length", value: value)) {
            try DaemonOptions(arguments: ["--segment-length", value])
        }
    }

    @Test(arguments: ["1", "80", "10000"])
    func segmentLengthAtTheLimitsIsAccepted(value: String) throws {
        #expect(try DaemonOptions(arguments: ["--segment-length", value]).segmentLength == Double(value))
    }

    @Test func unknownArgument() {
        #expect(throws: DaemonOptionsError.unknownArgument("--fast")) { try DaemonOptions(arguments: ["--fast"]) }
    }

    @Test(arguments: ["--help", "-h"])
    func helpIsRequested(flag: String) {
        #expect(throws: DaemonOptionsError.helpRequested) { try DaemonOptions(arguments: [flag]) }
    }
}
