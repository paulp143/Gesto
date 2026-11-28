#if os(Linux)
import CLinuxInput
import Foundation
import Glibc
import GestoLinuxKit

/// One evdev node (`/dev/input/eventN`), opened read-only and non-blocking.
///
/// Not `Sendable`: an instance lives on the reader thread only.
final class EvdevDevice {
    enum ReadResult: Equatable {
        /// `n` events were read into the buffer.
        case events(Int)
        case wouldBlock
        /// The device was unplugged (ENODEV).
        case deviceGone
        case failed(Int32)
    }

    let path: String
    let fd: Int32

    private init(path: String, fd: Int32) {
        self.path = path
        self.fd = fd
    }

    deinit {
        close()
    }

    private var isOpen = true

    /// `nil` on any open error (EACCES without rights, ENOENT after unplugging).
    static func open(path: String) -> EvdevDevice? {
        let fd = Glibc.open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        return EvdevDevice(path: path, fd: fd)
    }

    /// Reads name, ids and the capability bitmaps. `nil` if the basic event-type query fails.
    func capabilities() -> DeviceCapabilities? {
        guard let eventTypes = bits(type: 0, byteCount: 8) else { return nil }
        // A device without a capability class reports an error; an empty set is the right answer then.
        let keys = bits(type: UInt32(EV_KEY), byteCount: 96) ?? EvdevBitSet(bytes: [])
        let relative = bits(type: UInt32(EV_REL), byteCount: 8) ?? EvdevBitSet(bytes: [])
        let misc = bits(type: UInt32(EV_MSC), byteCount: 8) ?? EvdevBitSet(bytes: [])
        var propertyBytes = [UInt8](repeating: 0, count: 8)
        let propertyResult = propertyBytes.withUnsafeMutableBytes { gesto_evdev_get_properties(fd, $0.baseAddress, UInt32($0.count)) }
        let properties = propertyResult >= 0 ? EvdevBitSet(bytes: propertyBytes) : EvdevBitSet(bytes: [])

        var nameBytes = [CChar](repeating: 0, count: 256)
        _ = nameBytes.withUnsafeMutableBufferPointer { gesto_evdev_get_name(fd, $0.baseAddress, UInt32($0.count)) }
        var identifier = input_id()
        _ = gesto_evdev_get_id(fd, &identifier)

        return DeviceCapabilities(
            name: DeviceCapabilities.sanitizedName(
                String(decoding: nameBytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            ),
            busType: identifier.bustype, vendor: identifier.vendor, product: identifier.product, version: identifier.version,
            eventTypes: eventTypes, keys: keys, relativeAxes: relative, miscEvents: misc, properties: properties
        )
    }

    /// Timestamps then use CLOCK_MONOTONIC, the clock `MonotonicClock` reads for the latency measurement.
    func useMonotonicClock() -> Bool {
        gesto_evdev_set_clock(fd, CLOCK_MONOTONIC) == 0
    }

    func grab() -> Bool {
        gesto_evdev_grab(fd, 1) == 0
    }

    func ungrab() {
        _ = gesto_evdev_grab(fd, 0)
    }

    /// Reads as many whole events as fit into `buffer`.
    func read(into buffer: UnsafeMutableBufferPointer<input_event>) -> ReadResult {
        guard let base = buffer.baseAddress else { return .wouldBlock }
        let count = Glibc.read(fd, base, buffer.count * MemoryLayout<input_event>.stride)
        if count >= 0 {
            // A zero-byte read must not look like progress, or the drain loop would spin on it.
            let events = count / MemoryLayout<input_event>.stride
            return events > 0 ? .events(events) : .wouldBlock
        }
        switch errno {
        case EAGAIN: return .wouldBlock
        case ENODEV: return .deviceGone
        default: return .failed(errno)
        }
    }

    /// Idempotent. Closing also releases a grab.
    func close() {
        guard isOpen else { return }
        isOpen = false
        _ = Glibc.close(fd)
    }

    private func bits(type: UInt32, byteCount: Int) -> EvdevBitSet? {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let result = bytes.withUnsafeMutableBytes { gesto_evdev_get_bits(fd, type, $0.baseAddress, UInt32($0.count)) }
        return result >= 0 ? EvdevBitSet(bytes: bytes) : nil
    }
}
#endif
