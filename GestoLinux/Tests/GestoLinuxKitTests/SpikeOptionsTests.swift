import Testing
@testable import GestoLinuxKit

@Suite("SpikeOptions")
struct SpikeOptionsTests {
    @Test func defaults() throws {
        let options = try SpikeOptions(arguments: [])
        #expect(options == SpikeOptions())
        #expect(options.grabsDevices)
        #expect(options.segmentLength == 80)
        #expect(options.timeoutSeconds == 120)
    }

    @Test func noGrab() throws {
        #expect(try SpikeOptions(arguments: ["--no-grab"]).grabsDevices == false)
    }

    @Test func segmentLength() throws {
        #expect(try SpikeOptions(arguments: ["--segment-length", "60"]).segmentLength == 60)
    }

    @Test func timeoutZeroDisablesIt() throws {
        #expect(try SpikeOptions(arguments: ["--timeout", "0"]).timeoutSeconds == 0)
    }

    @Test func missingValue() {
        #expect(throws: SpikeOptionsError.missingValue("--timeout")) { try SpikeOptions(arguments: ["--timeout"]) }
    }

    @Test func nonNumericValue() {
        #expect(throws: SpikeOptionsError.invalidValue(option: "--timeout", value: "soon")) {
            try SpikeOptions(arguments: ["--timeout", "soon"])
        }
    }

    @Test(arguments: ["0", "-5", "nan", "inf"])
    func nonPositiveOrNonFiniteSegmentLengthIsInvalid(value: String) {
        #expect(throws: SpikeOptionsError.invalidValue(option: "--segment-length", value: value)) {
            try SpikeOptions(arguments: ["--segment-length", value])
        }
    }

    @Test func unknownArgument() {
        #expect(throws: SpikeOptionsError.unknownArgument("--fast")) { try SpikeOptions(arguments: ["--fast"]) }
    }

    @Test(arguments: ["--help", "-h"])
    func helpIsRequested(flag: String) {
        #expect(throws: SpikeOptionsError.helpRequested) { try SpikeOptions(arguments: [flag]) }
    }
}
