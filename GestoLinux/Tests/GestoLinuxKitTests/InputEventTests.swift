import Testing
@testable import GestoLinuxKit

@Suite("InputEvent")
struct InputEventTests {
    @Test func timestampCombinesSecondsAndMicroseconds() {
        let event = InputEvent(type: EventType.rel, code: EventCode.relX, value: 1, seconds: 3, microseconds: 250_000)
        #expect(event.timestamp == 3.25)
    }

    @Test func synReportIsTypeZeroCodeZeroValueZero() {
        let event = InputEvent.synReport()
        #expect(event.type == 0)
        #expect(event.code == 0)
        #expect(event.value == 0)
    }
}
