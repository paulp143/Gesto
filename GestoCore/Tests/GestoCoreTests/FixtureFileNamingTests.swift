import Testing
@testable import GestoCore

@Suite("Fixture file naming")
struct FixtureFileNamingTests {
    @Test func emptyDirectoryStartsAtOne() {
        #expect(FixtureFileNaming.nextRecordingNames(count: 3, existing: [])
            == ["recording_001", "recording_002", "recording_003"])
    }

    @Test func continuesAfterHighestRecording() {
        #expect(FixtureFileNaming.nextRecordingNames(count: 1, existing: ["recording_001", "recording_007"])
            == ["recording_008"])
    }

    @Test func ignoresUnrelatedNames() {
        #expect(FixtureFileNaming.nextRecordingNames(count: 1, existing: ["right", "recording_abc", "recording_"])
            == ["recording_001"])
    }

    @Test func growsBeyondThreeDigits() {
        #expect(FixtureFileNaming.nextRecordingNames(count: 2, existing: ["recording_999"])
            == ["recording_1000", "recording_1001"])
    }

    @Test func hugeNumbersDoNotOverflow() {
        #expect(FixtureFileNaming.nextRecordingNames(count: 1, existing: ["recording_9223372036854775807"])
            == ["recording_001"])
    }

    @Test func zeroCountGivesNoNames() {
        #expect(FixtureFileNaming.nextRecordingNames(count: 0, existing: []).isEmpty)
        #expect(FixtureFileNaming.nextRecordingNames(count: -1, existing: []).isEmpty)
    }
}
