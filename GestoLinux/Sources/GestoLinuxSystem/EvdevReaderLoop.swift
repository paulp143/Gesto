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
    /// Read end of the control pipe (issue #177): the main actor writes a new tolerance into it as the 8 bytes
    /// of the `Double` bit pattern, little endian, while the reader runs. Non-blocking.
    let controlReadFD: Int32
    /// The tolerance to start with; later values arrive through `controlReadFD`.
    let recognizer: RecognizerConfiguration
    /// The trigger to start with; later values arrive through the control pipe (issue #282).
    let trigger: GestureTrigger
    /// Whether the page in front is blocked at the start (issue #336); later values arrive through the control pipe.
    let gesturesBlocked: Bool
    /// Where the modifiers of a button trigger are asked.
    let modifierProbeKind: ModifierProbeKind
    /// A duplicate of the extension's probe connection, owned by the reader; later ones arrive through the control
    /// pipe. Only for `.shell`.
    let shellProbe: Int32?
    let grabsDevices: Bool
    let log: @Sendable (String) -> Void
    /// Called on the reader thread for every finished stroke.
    let onStrokeEnd: @Sendable (StrokeEnd) -> Void
    /// `false` (Wayland, no agent): progress is still taken from the engine but never reported.
    let reportsProgress: Bool
    /// Called on the reader thread after the batch was written, at most once per batch and only when
    /// the progress changed (press, leaving the click radius, new direction), never per motion frame.
    let onStrokeProgress: @Sendable (StrokeProgress) -> Void
    /// Called on the reader thread after the batch was written, at most once per batch, when a coalesced
    /// trail tick is due (issue #177). Only with `reportsProgress`.
    let onTrailTick: @Sendable () -> Void
    /// Called on the reader thread after the batch was written, at most once per batch, when a press of the trigger
    /// button passed through because the page is blocked (issue #336).
    let onBlockedPress: @Sendable () -> Void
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
    /// A press seen in the batch being served. Kept apart from `pendingProgress`: a down and the first
    /// visible motion can land in one batch, and the press (which starts the trail) must not be overwritten.
    private var pendingPressed = false
    /// A coalesced trail tick of the batch being served (issue #177).
    private var pendingTrailTick = false
    /// A press of the batch that was let through on a blocked page.
    private var pendingBlockedPress = false
    /// The tolerance for strokes that start now; changed through the control pipe (issue #177).
    private var recognizer: RecognizerConfiguration
    /// The trigger the devices and the key-stroke engine follow (issue #282).
    private var trigger: GestureTrigger
    /// The page in front is blocked: a press of the trigger button passes through (issue #336). Read at the press only.
    private var gesturesBlocked: Bool
    /// Strokes of a held key or modifier trigger, fed with the key events and the frames of every mouse.
    private var keyStroke: KeyStrokeEngine
    /// Reads the modifiers at a press of a button trigger with modifiers (issue #282).
    private var modifiers: ModifierProbeSlot
    /// `false` once the control pipe hung up; its poll entry is then ignored instead of spinning.
    private var controlIsOpen = true
    /// Turns the bytes of the control pipe into tolerances.
    private var controlDecoder = ReaderControlDecoder()
    /// Reused for each drain of the control pipe.
    private var controlMessages: [ReaderControlMessage] = []
    /// Index 0: stop pipe. Index 1: control pipe. Then the watcher, if any. Then one entry per device, in
    /// `devices` order.
    private var pollFDs: [pollfd] = []
    private var deviceOffset = 2

    init(configuration: ReaderLoopConfiguration) {
        self.configuration = configuration
        self.recognizer = configuration.recognizer
        self.trigger = configuration.trigger
        self.gesturesBlocked = configuration.gesturesBlocked
        self.modifiers = ModifierProbeSlot(
            kind: configuration.modifierProbeKind, shellDescriptor: configuration.shellProbe
        )
        self.keyStroke = KeyStrokeEngine(tracker: StrokeTracker(trigger: configuration.trigger, configuration: configuration.recognizer))
        output.reserveCapacity(Self.bufferCapacity)
        pendingEnds.reserveCapacity(4)
    }

    /// Returns after a stop request or a fatal poll error. Ungrabs, destroys the twins and logs the
    /// latency summary on the way out.
    mutating func run() {
        modifiers.follow(trigger)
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
            if pollFDs[1].revents != 0 { handleControl(revents: Int32(pollFDs[1].revents)) }

            var gone: [Int] = []
            for index in devices.indices {
                let revents = Int32(pollFDs[deviceOffset + index].revents)
                if revents == 0 { continue }
                if !serve(devices[index], revents: revents, buffer: buffer) { gone.append(index) }
            }
            // A key or modifier stroke ends through the control pipe, often with every mouse at rest: without
            // this its action would wait for the next mouse event. A served device has emptied the list already.
            deliverEnds()
            for index in gone.reversed() { remove(at: index) }

            let hotplug = watcher != nil && Int32(pollFDs[2].revents) & Int32(POLLIN) != 0
            if hotplug { handleHotplug() }
            if !gone.isEmpty || hotplug { rebuildPollFDs() }
        }

        closeProbeDescriptors()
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
        let engine = GestureFrameEngine(tracker: StrokeTracker(trigger: trigger, configuration: recognizer))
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
        // A negative descriptor is skipped by poll, so a hung-up control pipe cannot make the loop spin.
        pollFDs.append(pollfd(fd: controlIsOpen ? configuration.controlReadFD : -1, events: Int16(POLLIN), revents: 0))
        deviceOffset = 2
        if let watcher {
            pollFDs.append(pollfd(fd: watcher.fd, events: Int16(POLLIN), revents: 0))
            deviceOffset = 3
        }
        for device in devices {
            pollFDs.append(pollfd(fd: device.source.fd, events: Int16(POLLIN), revents: 0))
        }
    }

    // MARK: Control (issue #177)

    /// Reads the control pipe empty and applies the newest tolerance. Runs only when the settings changed.
    private mutating func handleControl(revents: Int32) {
        if revents & Int32(POLLIN) != 0 { drainControl() }
        if revents & Int32(POLLERR | POLLHUP | POLLNVAL) != 0, revents & Int32(POLLIN) == 0 {
            controlIsOpen = false
            pollFDs[1].fd = -1
        }
    }

    /// Reads the control pipe empty and applies every message in the order it was written.
    private mutating func drainControl() {
        var chunk = [UInt8](repeating: 0, count: 64)
        while true {
            let count = chunk.withUnsafeMutableBytes { Glibc.read(configuration.controlReadFD, $0.baseAddress, $0.count) }
            if count < 0, errno == EINTR { continue }
            if count <= 0 { break }
            controlDecoder.append(chunk[0..<count], into: &controlMessages)
        }
        for message in controlMessages {
            // What is already finished goes out first, so a new press never overtakes an end.
            deliverEnds()
            apply(message)
            collectKeyStroke()
            deliverProgress()
        }
        controlMessages.removeAll(keepingCapacity: true)
    }

    /// Closes the held probe connection and every one still waiting in the control pipe, which would leak otherwise.
    private mutating func closeProbeDescriptors() {
        var chunk = [UInt8](repeating: 0, count: 64)
        while controlIsOpen {
            let count = chunk.withUnsafeMutableBytes { Glibc.read(configuration.controlReadFD, $0.baseAddress, $0.count) }
            if count < 0, errno == EINTR { continue }
            if count <= 0 { break }
            controlDecoder.append(chunk[0..<count], into: &controlMessages)
        }
        for case .shellProbe(let descriptor) in controlMessages where descriptor >= 0 {
            _ = Glibc.close(descriptor)
        }
        controlMessages.removeAll()
        modifiers.close()
    }

    private mutating func apply(_ message: ReaderControlMessage) {
        switch message {
        case .tolerance(let length):
            recognizer = RecognizerConfiguration(minimumSegmentLength: length)
            for device in devices { device.engine.setConfiguration(recognizer) }
            keyStroke.setConfiguration(recognizer)
        case .trigger(let spec):
            changeTrigger(spec.trigger())
        case .keyInput(let input):
            if let end = keyStroke.handle(input, timestamp: Self.now()) {
                pendingEnds.append(end)
            }
        case .shellProbe(let descriptor):
            modifiers.replaceShellDescriptor(descriptor >= 0 ? descriptor : nil)
        case .cancelKeyStroke:
            if keyStroke.cancelStroke() { pendingEnds.append(.withoutGesture) }
        case .gesturesBlocked(let blocked):
            // Only the next press looks at it; a stroke that is running is not cancelled.
            gesturesBlocked = blocked
        }
    }

    /// Collects what the stroke of a key or modifier trigger has new, as for the stroke of a mouse button. It goes
    /// out through `deliverProgress()`: after the twin was written for a served device, and at once for a key event,
    /// which comes with no mouse event.
    private mutating func collectKeyStroke() {
        // Always taken, so no stale progress waits in the engine; reported only when wanted.
        let pressed = keyStroke.takePressed()
        let progress = keyStroke.takeProgress()
        let tick = keyStroke.takeTrailTick()
        collect(pressed: pressed, progress: progress, tick: tick)
    }

    private mutating func collect(pressed: Bool, progress: StrokeProgress?, tick: Bool) {
        guard configuration.reportsProgress else { return }
        if pressed { pendingPressed = true }
        if let progress, progress != .pressed { pendingProgress = progress }
        if tick { pendingTrailTick = true }
    }

    /// Reports the collected progress, at most once per batch: the press first, then the progress, then the tick.
    private mutating func deliverProgress() {
        if pendingPressed {
            configuration.onStrokeProgress(.pressed)
            pendingPressed = false
        }
        if let progress = pendingProgress {
            configuration.onStrokeProgress(progress)
            pendingProgress = nil
        }
        if pendingTrailTick {
            configuration.onTrailTick()
            pendingTrailTick = false
        }
        if pendingBlockedPress {
            configuration.onBlockedPress()
            pendingBlockedPress = false
        }
    }

    /// Switches every stroke engine to `newTrigger`. Strokes in progress end without a gesture.
    private mutating func changeTrigger(_ newTrigger: GestureTrigger) {
        guard newTrigger != trigger else { return }
        trigger = newTrigger
        for device in devices {
            if device.engine.cancelStroke() { pendingEnds.append(.withoutGesture) }
            device.engine.setTrigger(newTrigger)
        }
        if keyStroke.cancelStroke() { pendingEnds.append(.withoutGesture) }
        keyStroke = KeyStrokeEngine(tracker: StrokeTracker(trigger: newTrigger, configuration: recognizer))
        modifiers.follow(newTrigger)
    }

    /// Monotonic seconds for the trail throttle of key strokes; the key events carry no kernel time.
    private static func now() -> Double {
        ProcessInfo.processInfo.systemUptime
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
            deliverProgress()
            deliverEnds()
        } else if revents & Int32(POLLERR | POLLHUP | POLLNVAL) != 0 {
            isAlive = false
        }
        return isAlive
    }

    private mutating func deliverEnds() {
        for end in pendingEnds { configuration.onStrokeEnd(end) }
        pendingEnds.removeAll(keepingCapacity: true)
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
            let probe = modifiers.probe
            let wanted = trigger.requiredModifiers
            if let end = device.engine.process(device.assembler.frame, into: &output, readModifiers: {
                // Yes is the wanted set, no is none, unknown lets the press pass through.
                guard let wanted, let matches = probe?.matches(wanted) else { return nil }
                return matches ? wanted : []
            }, isBlocked: gesturesBlocked) {
                pendingEnds.append(end)
            }
            if keyStroke.isStrokeActive, let end = keyStroke.observe(device.assembler.frame) {
                pendingEnds.append(end)
            }
            // The motion of a key stroke: its first movement, new directions and trail ticks.
            if keyStroke.isStrokeActive { collectKeyStroke() }
            // Always taken, so no stale progress waits in the engine; reported only when wanted.
            let pressed = device.engine.takePressed()
            let progress = device.engine.takeProgress()
            let tick = device.engine.takeTrailTick()
            // A press must not be lost when the first motion shares its frame or its batch (issue #177):
            // the engine reports it apart from the progress, and it is sent before the progress.
            collect(pressed: pressed, progress: progress, tick: tick)
            // Reported whatever `reportsProgress` says: it is not about drawing.
            if device.engine.takeBlockedPress() { pendingBlockedPress = true }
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
