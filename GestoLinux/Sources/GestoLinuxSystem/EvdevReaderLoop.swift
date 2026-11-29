#if os(Linux)
import CLinuxInput
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// What the reader loop needs from its owner. Everything is `Sendable`; all mutable state is created
/// on the reader thread.
struct ReaderLoopConfiguration: Sendable {
    /// Read end of the stop pipe. Becomes readable when `LinuxGestureInputSource.stop()` is called.
    let stopReadFD: Int32
    let recognizer: RecognizerConfiguration
    let grabsDevices: Bool
    let log: @Sendable (String) -> Void
    /// Called on the reader thread for every finished stroke.
    let onStrokeEnd: @Sendable (StrokeEnd) -> Void
    /// `false` (Wayland, no agent): progress is still taken from the engine but never reported.
    let reportsProgress: Bool
    /// Called on the reader thread after the batch was written, at most once per batch and only when
    /// the progress changed (press, leaving the click radius, new direction), never per motion frame.
    let onStrokeProgress: @Sendable (StrokeProgress) -> Void
    /// Called on the reader thread when `run()` returns, for a requested stop and for a fatal error alike.
    let onExit: @Sendable () -> Void
}

/// The poll loop on the reader thread: reads every mouse, feeds the strokes and mirrors the events
/// through the uinput twins.
///
/// One blocking `poll(2)` with an infinite timeout watches the stop pipe, an inotify descriptor on
/// `/dev/input` (hotplug) and all mice, so the idle cost is zero. All state lives on the reader
/// thread; nothing here is shared.
struct EvdevReaderLoop {
    /// One grabbed mouse. A class so the hot path can touch its parts without copying arrays.
    private final class MouseDevice {
        let source: EvdevDevice
        let name: String
        let spec: VirtualDeviceSpec
        let usesMonotonicClock: Bool
        var twin: UInputDevice?
        var assembler = InputFrameAssembler()
        var engine: GestureFrameEngine

        init(source: EvdevDevice, name: String, spec: VirtualDeviceSpec, usesMonotonicClock: Bool,
             twin: UInputDevice?, engine: GestureFrameEngine) {
            self.source = source
            self.name = name
            self.spec = spec
            self.usesMonotonicClock = usesMonotonicClock
            self.twin = twin
            self.engine = engine
        }
    }

    private static let bufferCapacity = 64
    private static let inputDirectory = "/dev/input"

    private let configuration: ReaderLoopConfiguration
    private var devices: [MouseDevice] = []
    private var watcher: InotifyWatcher?
    private var histogram = LatencyHistogram()
    /// Events for the twin of the device being served. Reused; never reallocated on the hot path.
    private var output: [InputEvent] = []
    /// Stroke ends of the batch being served. Fired only after the batch was written to the twin, so
    /// a shortcut can never overtake the mouse events that preceded it.
    private var pendingEnds: [StrokeEnd] = []
    /// Last progress of the batch being served; fired after the twin write, before the stroke ends.
    private var pendingProgress: StrokeProgress?
    /// Index 0: stop pipe. Then the watcher, if any. Then one entry per device, in `devices` order.
    private var pollFDs: [pollfd] = []
    private var deviceOffset = 1

    init(configuration: ReaderLoopConfiguration) {
        self.configuration = configuration
        output.reserveCapacity(Self.bufferCapacity)
        pendingEnds.reserveCapacity(4)
    }

    /// Returns after a stop request or a fatal poll error. Ungrabs, destroys the twins and logs the
    /// latency summary on the way out.
    mutating func run() {
        let buffer = UnsafeMutableBufferPointer<input_event>.allocate(capacity: Self.bufferCapacity)
        buffer.initialize(repeating: input_event())
        defer { buffer.deallocate() }

        watcher = InotifyWatcher(directory: Self.inputDirectory)
        if watcher == nil { configuration.log("hotplug unavailable: cannot watch \(Self.inputDirectory)") }
        scanExistingDevices()
        if devices.isEmpty { configuration.log("no mouse found; waiting for one to be plugged in") }
        rebuildPollFDs()

        loop: while true {
            let ready = poll(&pollFDs, nfds_t(pollFDs.count), -1)
            if ready < 0 {
                if errno == EINTR { continue }
                configuration.log("poll failed (errno \(errno)); stopping")
                break
            }
            if pollFDs[0].revents != 0 { break loop }

            var gone: [Int] = []
            for index in devices.indices {
                let revents = Int32(pollFDs[deviceOffset + index].revents)
                if revents == 0 { continue }
                if !serve(devices[index], revents: revents, buffer: buffer) { gone.append(index) }
            }
            for index in gone.reversed() { remove(at: index) }

            let hotplug = watcher != nil && Int32(pollFDs[1].revents) & Int32(POLLIN) != 0
            if hotplug { handleHotplug() }
            if !gone.isEmpty || hotplug { rebuildPollFDs() }
        }

        for device in devices { release(device) }
        devices.removeAll()
        watcher?.close()
        configuration.log(histogram.summary)
        configuration.onExit()
    }

    // MARK: Devices

    private mutating func scanExistingDevices() {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: Self.inputDirectory) else { return }
        for name in names.sorted() where EventNodeName.isEventNode(name) {
            let path = "\(Self.inputDirectory)/\(name)"
            if !devices.contains(where: { $0.source.path == path }) { addDevice(path: path) }
        }
    }

    private mutating func handleHotplug() {
        guard let watcher else { return }
        let mask = UInt32(IN_CREATE | IN_ATTRIB)
        let events = watcher.readEvents()
        if events.contains(where: { $0.mask & UInt32(IN_Q_OVERFLOW) != 0 }) {
            // Events were lost: a new device may have been missed, so look at the directory again.
            configuration.log("inotify queue overflowed; rescanning \(Self.inputDirectory)")
            scanExistingDevices()
        }
        for event in events where event.mask & mask != 0 && EventNodeName.isEventNode(event.name) {
            let path = "\(Self.inputDirectory)/\(event.name)"
            // EACCES right after IN_CREATE is normal; udev's later IN_ATTRIB retries.
            if !devices.contains(where: { $0.source.path == path }) { addDevice(path: path) }
        }
    }

    /// Opens `path`; keeps it only if it is a mouse that is not one of Gesto's own devices.
    private mutating func addDevice(path: String) {
        guard let source = EvdevDevice.open(path: path) else { return }
        // Capability ioctls only; nothing is read from devices that are not mice (keyboards in particular).
        guard let capabilities = source.capabilities(), capabilities.role == .mouse else {
            if let capabilities = source.capabilities(), capabilities.role == .other,
               capabilities.hasPointerMotion, capabilities.hasKeyboardKeys {
                configuration.log("skipping \(capabilities.name) (\(path)): it has keyboard keys, so it is never grabbed")
            }
            source.close()
            return
        }
        let usesMonotonicClock = source.useMonotonicClock()
        let spec = VirtualDeviceSpec(mirroring: capabilities)
        var twin: UInputDevice?
        if configuration.grabsDevices {
            do {
                twin = try UInputDevice.make(spec)
                if !source.grab() {
                    configuration.log("cannot grab \(capabilities.name); leaving it untouched")
                    twin?.destroy()
                    twin = nil
                }
            } catch {
                configuration.log("cannot mirror \(capabilities.name): \(error); leaving it untouched")
            }
        }
        let engine = GestureFrameEngine(tracker: StrokeTracker(configuration: configuration.recognizer))
        devices.append(MouseDevice(
            source: source, name: capabilities.name, spec: spec, usesMonotonicClock: usesMonotonicClock,
            twin: twin, engine: engine
        ))
        configuration.log("using \(capabilities.name) (\(path))\(twin == nil ? ", read only" : "")")
    }

    private mutating func remove(at index: Int) {
        let device = devices.remove(at: index)
        if device.engine.cancelStroke() { configuration.onStrokeEnd(.withoutGesture) }
        release(device)
        configuration.log("device removed: \(device.name)")
    }

    private func release(_ device: MouseDevice) {
        device.source.ungrab()
        device.twin?.destroy()
        device.source.close()
    }

    private mutating func rebuildPollFDs() {
        pollFDs.removeAll(keepingCapacity: true)
        pollFDs.append(pollfd(fd: configuration.stopReadFD, events: Int16(POLLIN), revents: 0))
        deviceOffset = 1
        if let watcher {
            pollFDs.append(pollfd(fd: watcher.fd, events: Int16(POLLIN), revents: 0))
            deviceOffset = 2
        }
        for device in devices {
            pollFDs.append(pollfd(fd: device.source.fd, events: Int16(POLLIN), revents: 0))
        }
    }

    // MARK: Hot path

    /// Drains `device`, runs its frames through the engine and writes the result to its twin.
    /// Returns `false` if the device is gone and must be removed.
    private mutating func serve(_ device: MouseDevice, revents: Int32, buffer: UnsafeMutableBufferPointer<input_event>) -> Bool {
        var isAlive = true
        if revents & Int32(POLLIN) != 0 {
            drain: while true {
                switch device.source.read(into: buffer) {
                case .events(let count):
                    for index in 0..<count { accept(buffer[index], from: device) }
                case .wouldBlock:
                    break drain
                case .deviceGone:
                    isAlive = false
                    break drain
                case .failed(let code):
                    configuration.log("read failed on \(device.name) (errno \(code))")
                    isAlive = false
                    break drain
                }
            }
            forward(from: device)
            if let progress = pendingProgress {
                configuration.onStrokeProgress(progress)
                pendingProgress = nil
            }
            for end in pendingEnds { configuration.onStrokeEnd(end) }
            pendingEnds.removeAll(keepingCapacity: true)
        } else if revents & Int32(POLLERR | POLLHUP | POLLNVAL) != 0 {
            isAlive = false
        }
        return isAlive
    }

    private mutating func accept(_ raw: input_event, from device: MouseDevice) {
        let event = InputEvent(
            type: raw.type, code: raw.code, value: raw.value,
            seconds: Int(raw.time.tv_sec), microseconds: Int(raw.time.tv_usec)
        )
        switch device.assembler.append(event) {
        case .incomplete:
            break
        case .complete:
            if let end = device.engine.process(device.assembler.frame, into: &output) {
                pendingEnds.append(end)
            }
            // Always taken, so no stale progress waits in the engine; reported only when wanted.
            let progress = device.engine.takeProgress()
            if configuration.reportsProgress, let progress { pendingProgress = progress }
            device.assembler.clear()
        case .dropped:
            // The kernel buffer overflowed: the stroke state cannot be trusted and a button-up may be
            // lost. Release whatever the twin holds down; a physical button-up that arrives later
            // passes through as an orphan, harmless as on macOS.
            if device.engine.resynchronize(into: &output) { pendingEnds.append(.withoutGesture) }
        }
    }

    /// One `write(2)` per drained batch. Without a twin (no grab) the real events already reach the
    /// compositor, so the output is dropped.
    private mutating func forward(from device: MouseDevice) {
        defer { output.removeAll(keepingCapacity: true) }
        guard !output.isEmpty, let twin = device.twin else { return }
        output.removeAll { !device.spec.forwards($0) }
        guard let last = output.last else { return }
        if twin.write(output) {
            // Timestamp 0 means "no kernel time" (synthetic events); it would poison the histogram.
            if device.usesMonotonicClock, last.timestamp > 0 {
                histogram.record(microseconds: MonotonicClock.nowMicroseconds() - Int(last.timestamp * 1_000_000))
            }
        } else {
            // Fail open: hand the real device back to the system.
            configuration.log("write to the twin of \(device.name) failed; releasing the device")
            device.source.ungrab()
            twin.destroy()
            device.twin = nil
        }
    }
}
#endif
