/// One inotify record.
public struct InotifyEvent: Equatable, Sendable {
    public let mask: UInt32
    public let name: String

    public init(mask: UInt32, name: String) {
        self.mask = mask
        self.name = name
    }
}

/// Parses the byte stream returned by `read(2)` on an inotify descriptor.
public enum InotifyEventParser {
    private static let headerSize = 16

    /// Layout per record: wd Int32, mask UInt32, cookie UInt32, len UInt32, then `len` bytes of
    /// NUL-padded name, in native byte order. A truncated tail is ignored.
    public static func parse(_ bytes: UnsafeRawBufferPointer) -> [InotifyEvent] {
        var events: [InotifyEvent] = []
        var offset = 0
        while offset + headerSize <= bytes.count {
            let mask = bytes.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self)
            let length = Int(bytes.loadUnaligned(fromByteOffset: offset + 12, as: UInt32.self))
            guard offset + headerSize + length <= bytes.count else { break }
            let nameBytes = bytes[(offset + headerSize)..<(offset + headerSize + length)]
            let trimmed = nameBytes.prefix { $0 != 0 }
            events.append(InotifyEvent(mask: mask, name: String(decoding: trimmed, as: UTF8.self)))
            offset += headerSize + length
        }
        return events
    }
}

/// Names of evdev device nodes in `/dev/input`.
public enum EventNodeName {
    /// `true` for "event" followed by one or more ASCII digits.
    public static func isEventNode(_ name: String) -> Bool {
        guard name.hasPrefix("event") else { return false }
        let digits = name.dropFirst("event".count)
        return !digits.isEmpty && digits.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
