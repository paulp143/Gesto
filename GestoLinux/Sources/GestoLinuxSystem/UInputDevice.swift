#if os(Linux)
import CLinuxInput
import Foundation
import Glibc
import GestoLinuxKit

/// Why a uinput device could not be created; the payload is `errno`.
public enum UInputError: Error, Equatable, Sendable {
    case openFailed(Int32)
    case setupFailed(Int32)
    case createFailed(Int32)
}

/// A virtual input device created through `/dev/uinput`: the twin of a grabbed mouse, or the
/// keyboard that sends Gesto's shortcuts.
///
/// Not `Sendable`: each instance is used from one thread (the reader thread for twins, the main
/// actor for the keyboard).
final class UInputDevice {
    private let fd: Int32
    private var isCreated = true
    /// Reused for every write so the hot path does not allocate.
    private var rawEvents: [input_event] = []

    private init(fd: Int32) {
        self.fd = fd
        rawEvents.reserveCapacity(64)
    }

    deinit {
        destroy()
    }

    /// Mouse twin: enables every type, key, axis, misc event and property of `spec`.
    static func make(_ spec: VirtualDeviceSpec) throws(UInputError) -> UInputDevice {
        try create(
            name: spec.name, bus: spec.busType, vendor: spec.vendor, product: spec.product, version: spec.version,
            eventTypes: spec.eventTypes, keys: spec.keys, relativeAxes: spec.relativeAxes,
            miscEvents: spec.miscEvents, properties: spec.properties
        )
    }

    /// Virtual keyboard with every key of `LinuxKeyCode.virtualKeyboardKeys`.
    static func makeKeyboard() throws(UInputError) -> UInputDevice {
        try create(
            name: VirtualDeviceIdentity.keyboardName, bus: EventCode.busVirtual, vendor: 0x1, product: 0x1, version: 1,
            eventTypes: [EventType.syn, EventType.key], keys: Array(LinuxKeyCode.virtualKeyboardKeys),
            relativeAxes: [], miscEvents: [], properties: []
        )
    }

    /// Converts into the reusable `input_event` buffer (time zero; the kernel stamps the events) and
    /// issues one `write(2)`. `false` on any error or short write.
    func write(_ events: [InputEvent]) -> Bool {
        guard isCreated, !events.isEmpty else { return false }
        rawEvents.removeAll(keepingCapacity: true)
        for event in events {
            var raw = input_event()
            raw.type = event.type
            raw.code = event.code
            raw.value = event.value
            rawEvents.append(raw)
        }
        let total = rawEvents.count * MemoryLayout<input_event>.stride
        let written = rawEvents.withUnsafeBytes { Glibc.write(fd, $0.baseAddress, total) }
        return written == total
    }

    /// UI_DEV_DESTROY and close. Idempotent.
    func destroy() {
        guard isCreated else { return }
        isCreated = false
        _ = gesto_uinput_destroy(fd)
        _ = Glibc.close(fd)
    }

    private static func create(
        name: String, bus: UInt16, vendor: UInt16, product: UInt16, version: UInt16,
        eventTypes: [UInt16], keys: [UInt16], relativeAxes: [UInt16], miscEvents: [UInt16], properties: [UInt16]
    ) throws(UInputError) -> UInputDevice {
        let fd = Glibc.open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw .openFailed(errno) }

        var failed = false
        for type in eventTypes where gesto_uinput_enable_event_type(fd, Int32(type)) != 0 { failed = true }
        for code in keys where gesto_uinput_enable_key(fd, Int32(code)) != 0 { failed = true }
        for code in relativeAxes where gesto_uinput_enable_relative_axis(fd, Int32(code)) != 0 { failed = true }
        for code in miscEvents where gesto_uinput_enable_misc(fd, Int32(code)) != 0 { failed = true }
        for code in properties where gesto_uinput_enable_property(fd, Int32(code)) != 0 { failed = true }
        if failed || gesto_uinput_setup(fd, name, bus, vendor, product, version) != 0 {
            let error = errno
            _ = Glibc.close(fd)
            throw .setupFailed(error)
        }
        if gesto_uinput_create(fd) != 0 {
            let error = errno
            _ = Glibc.close(fd)
            throw .createFailed(error)
        }
        return UInputDevice(fd: fd)
    }
}
#endif
