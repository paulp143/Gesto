import Testing
@testable import GestoLinuxKit

@Suite("InotifyEventParser")
struct InotifyEventParserTests {
    /// One inotify record: wd, mask, cookie, len, then the NUL-padded name.
    private static func record(mask: UInt32, name: String, padding: Int = 4) -> [UInt8] {
        var nameBytes = Array(name.utf8)
        let length = name.isEmpty ? 0 : nameBytes.count + 1 + (padding - (nameBytes.count + 1) % padding) % padding
        nameBytes += [UInt8](repeating: 0, count: length - nameBytes.count)
        var bytes: [UInt8] = []
        for value in [UInt32(1), mask, 0, UInt32(length)] {
            withUnsafeBytes(of: value) { bytes += $0 }
        }
        return bytes + nameBytes
    }

    private static func parse(_ bytes: [UInt8]) -> [InotifyEvent] {
        bytes.withUnsafeBytes { InotifyEventParser.parse($0) }
    }

    @Test func parsesOneEvent() {
        #expect(Self.parse(Self.record(mask: 0x100, name: "event7")) == [InotifyEvent(mask: 0x100, name: "event7")])
    }

    @Test func parsesTwoEventsBackToBack() {
        let bytes = Self.record(mask: 0x100, name: "event1") + Self.record(mask: 0x4, name: "event22")
        #expect(Self.parse(bytes) == [InotifyEvent(mask: 0x100, name: "event1"), InotifyEvent(mask: 0x4, name: "event22")])
    }

    @Test func stripsNulPadding() {
        #expect(Self.parse(Self.record(mask: 1, name: "a", padding: 16)) == [InotifyEvent(mask: 1, name: "a")])
    }

    @Test func handlesZeroLengthName() {
        #expect(Self.parse(Self.record(mask: 2, name: "")) == [InotifyEvent(mask: 2, name: "")])
    }

    @Test func ignoresTruncatedTail() {
        let complete = Self.record(mask: 0x100, name: "event3")
        let truncated = Array(Self.record(mask: 0x100, name: "event4").dropLast(3))
        #expect(Self.parse(complete + truncated) == [InotifyEvent(mask: 0x100, name: "event3")])
        #expect(Self.parse([1, 2, 3]).isEmpty)
    }

    @Test(arguments: [("event0", true), ("event12", true), ("mouse0", false), ("event", false), ("eventX", false), ("event1a", false)])
    func eventNodeNames(name: String, expected: Bool) {
        #expect(EventNodeName.isEventNode(name) == expected)
    }
}
