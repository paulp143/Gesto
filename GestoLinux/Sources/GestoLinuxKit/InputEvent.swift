/// Platform-neutral mirror of the kernel's `struct input_event` (linux/input.h).
public struct InputEvent: Equatable, Sendable {
    public var seconds: Int
    public var microseconds: Int
    public var type: UInt16
    public var code: UInt16
    public var value: Int32

    public init(type: UInt16, code: UInt16, value: Int32, seconds: Int = 0, microseconds: Int = 0) {
        self.type = type
        self.code = code
        self.value = value
        self.seconds = seconds
        self.microseconds = microseconds
    }

    /// `seconds + microseconds * 1e-6`, monotonic once the device uses CLOCK_MONOTONIC.
    public var timestamp: Double {
        Double(seconds) + Double(microseconds) * 1e-6
    }

    /// The SYN_REPORT event that ends a frame.
    public static func synReport(seconds: Int = 0, microseconds: Int = 0) -> InputEvent {
        InputEvent(type: EventType.syn, code: EventCode.synReport, value: 0, seconds: seconds, microseconds: microseconds)
    }
}

/// Kernel event types (linux/input-event-codes.h).
public enum EventType {
    public static let syn: UInt16 = 0
    public static let key: UInt16 = 1
    public static let rel: UInt16 = 2
    public static let abs: UInt16 = 3
    public static let msc: UInt16 = 4
}

/// Kernel event codes used by Gesto (linux/input-event-codes.h).
public enum EventCode {
    public static let synReport: UInt16 = 0
    public static let synDropped: UInt16 = 3
    public static let relX: UInt16 = 0
    public static let relY: UInt16 = 1
    public static let relHWheel: UInt16 = 6
    public static let relWheel: UInt16 = 8
    public static let relWheelHiRes: UInt16 = 11
    public static let relHWheelHiRes: UInt16 = 12
    /// Keys no mouse has; any of them marks a device as a keyboard (KEY_Q, KEY_ENTER, KEY_A, KEY_SPACE, KEY_Z).
    public static let typingKeys: [UInt16] = [16, 28, 30, 57, 44]
    public static let btnLeft: UInt16 = 0x110
    public static let btnRight: UInt16 = 0x111
    public static let btnMiddle: UInt16 = 0x112
    /// Side and extra buttons (BTN_SIDE ... BTN_TASK), numbered 3 ... 7 as `PointerButton.other`.
    public static let btnSide: UInt16 = 0x113
    public static let btnTask: UInt16 = 0x117
    public static let keyEsc: UInt16 = 1
    public static let btnToolFinger: UInt16 = 0x145
    public static let btnTouch: UInt16 = 0x14a
    public static let mscScan: UInt16 = 4
    public static let busVirtual: UInt16 = 0x06
}
