#if os(Linux)
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// evdev/uinput implementation of GestoCore's input hook.
///
/// `start()` spawns the reader thread (`EvdevReaderLoop`); finished strokes hop once to the main
/// actor through `onStrokeEnd`, progress changes for the HUD through `onStrokeProgress`. `stop()` wakes the thread through a pipe and waits for it.
@MainActor
public final class LinuxGestureInputSource: GestureInputSource {
    private static let stopTimeoutSeconds = 2.0

    /// The tolerance the reader uses or will use at its next start (issue #177).
    private(set) var recognizerConfiguration: RecognizerConfiguration
    /// The trigger the reader uses or will use at its next start (issue #282).
    private(set) var trigger: GestureTrigger = .secondaryButtonDrag
    /// The page in front is blocked (issue #336): the reader lets a press of the trigger button through. Kept like the
    /// trigger and the tolerance, so it survives a pause and a restart of the reader: it is part of the configuration
    /// of every reader that starts.
    private(set) var gesturesBlocked = false
    /// Writes of the block that went through, and the value the last reader started with, for tests.
    private(set) var gesturesBlockedWriteCount = 0
    private(set) var startedWithBlock: Bool?
    /// `true` while the last write of the block did not go through; the next call sends it again.
    private var gesturesBlockedWriteIsPending = false
    /// Trigger and key-event writes that went through, for tests.
    private(set) var triggerWriteCount = 0
    private(set) var keyInputWriteCount = 0
    /// Key events the full control pipe refused. The key code is never logged.
    private(set) var droppedKeyInputs = 0
    /// `true` while the last trigger write did not go through; the next call sends it again.
    private var triggerWriteIsPending = false
    private let grabsDevices: Bool
    private let modifierProbeKind: ModifierProbeKind
    /// The extension's probe connection (the original). It outlives the readers, each of which gets a duplicate; it
    /// is closed only when replaced and when the source goes away.
    private var shellProbe: Int32?
    /// `true` while the reader has not heard of the last probe connection.
    private var probeWriteIsPending = false
    /// `true` while a cancelled key stroke did not fit into the control pipe.
    private var cancelWriteIsPending = false
    private let log: @Sendable (String) -> Void
    private let reportsProgress: Bool
    private let onStrokeProgress: @MainActor @Sendable (StrokeProgress) -> Void
    private let onStrokeEnd: @MainActor @Sendable (StrokeEnd) -> Void
    private let onTrailTick: @MainActor @Sendable () -> Void
    private let onBlockedPress: @MainActor @Sendable () -> Void

    /// How often a new tolerance was written to the reader, for tests.
    private(set) var recognizerWriteCount = 0
    /// `true` if the last write to the control pipe did not go through (the pipe was full); the next
    /// `setRecognizerConfiguration` call then sends the value again, even if it did not change.
    private var controlWriteIsPending = false

    /// Called on the main actor when the reader thread ended on its own (not after `stop()`), for
    /// example after a failed `poll`. Not unit-tested: such an end needs a fatal kernel error that
    /// Docker cannot produce; the stop-generation check in `readerDidExit` keeps it quiet on `stop()`.
    public var onReaderStopped: (@MainActor () -> Void)?

    private var stopPipe: (read: Int32, write: Int32)?
    /// Carries a new tolerance to the reader thread without a lock (issue #177). Both ends are non-blocking.
    private var controlPipe: (read: Int32, write: Int32)?
    private var finished: DispatchSemaphore?
    /// Identifies the current reader thread; exit notices of an earlier one are ignored.
    private var generation = 0
    private var readerEnded = false

    /// `false` once the reader thread has ended on its own (for example after a failed `poll`), so the
    /// owner can notice that the source is no longer serving the mouse.
    public var isRunning: Bool { stopPipe != nil && !readerEnded }

    public init(
        configuration: RecognizerConfiguration,
        grabsDevices: Bool,
        reportsProgress: Bool,
        modifierProbeKind: ModifierProbeKind = .x11,
        log: @escaping @Sendable (String) -> Void,
        onStrokeProgress: @escaping @MainActor @Sendable (StrokeProgress) -> Void,
        onStrokeEnd: @escaping @MainActor @Sendable (StrokeEnd) -> Void,
        onTrailTick: @escaping @MainActor @Sendable () -> Void = {},
        onBlockedPress: @escaping @MainActor @Sendable () -> Void = {}
    ) {
        self.recognizerConfiguration = configuration
        self.grabsDevices = grabsDevices
        self.modifierProbeKind = modifierProbeKind
        self.reportsProgress = reportsProgress
        self.log = log
        self.onStrokeProgress = onStrokeProgress
        self.onStrokeEnd = onStrokeEnd
        self.onTrailTick = onTrailTick
        self.onBlockedPress = onBlockedPress
    }

    deinit {
        if let shellProbe { _ = Glibc.close(shellProbe) }
    }

    /// Takes ownership of the extension's probe connection; `nil` means there is none. A running reader gets a
    /// duplicate, a stopped one at its start.
    public func setShellProbe(_ descriptor: Int32?) {
        if let shellProbe { _ = Glibc.close(shellProbe) }
        shellProbe = descriptor
        sendShellProbe()
    }

    /// A duplicate of the probe connection for a reader, `nil` without one.
    private func duplicateOfShellProbe() -> Int32? {
        guard let shellProbe else { return nil }
        let duplicate = fcntl(shellProbe, F_DUPFD_CLOEXEC, 0)
        return duplicate >= 0 ? duplicate : nil
    }

    /// Never blocks: a write that does not go through closes its duplicate, and the next call sends again.
    private func sendShellProbe() {
        // A reader that ended on its own never takes the descriptor out of the pipe again.
        guard let control = controlPipe, isRunning else {
            probeWriteIsPending = false
            return
        }
        let duplicate = duplicateOfShellProbe()
        let bytes = ReaderControlDecoder.encode(.shellProbe(duplicate ?? -1))
        let written = bytes.withUnsafeBytes { Glibc.write(control.write, $0.baseAddress, $0.count) }
        probeWriteIsPending = written != bytes.count
        if probeWriteIsPending, let duplicate { _ = Glibc.close(duplicate) }
    }

    /// Ends the stroke of a key or modifier trigger without a gesture. Never blocks: a write that does not go
    /// through is sent again by the next call.
    public func cancelKeyStroke() {
        guard let control = controlPipe else { return }
        let bytes = ReaderControlDecoder.encode(.cancelKeyStroke)
        let written = bytes.withUnsafeBytes { Glibc.write(control.write, $0.baseAddress, $0.count) }
        cancelWriteIsPending = written != bytes.count
    }

    /// Hands a new tolerance to the reader thread (issue #177). Nothing happens if it did not change.
    /// Never blocks: a write of 8 bytes into a non-blocking pipe; if the pipe is full the value stays and is
    /// sent again by the next call. Before the start the value is only stored and used by `start()`.
    public func setRecognizerConfiguration(_ configuration: RecognizerConfiguration) {
        guard configuration != recognizerConfiguration || controlWriteIsPending else { return }
        recognizerConfiguration = configuration
        guard let control = controlPipe else { return }
        let bytes = ReaderControlDecoder.encode(.tolerance(configuration.minimumSegmentLength))
        let written = bytes.withUnsafeBytes { Glibc.write(control.write, $0.baseAddress, $0.count) }
        controlWriteIsPending = written != bytes.count
        if written == bytes.count { recognizerWriteCount += 1 }
    }

    /// Tells the reader whether the page in front is blocked (issue #336). Nothing happens if it did not change.
    /// Never blocks: a write that does not go through is sent again by the next call. Before the start the value is
    /// only stored and handed to the reader at `start()`. A stroke that is running is not touched.
    public func setGesturesBlocked(_ blocked: Bool) {
        guard blocked != gesturesBlocked || gesturesBlockedWriteIsPending else { return }
        gesturesBlocked = blocked
        guard let control = controlPipe else { return }
        let bytes = ReaderControlDecoder.encode(.gesturesBlocked(blocked))
        let written = bytes.withUnsafeBytes { Glibc.write(control.write, $0.baseAddress, $0.count) }
        gesturesBlockedWriteIsPending = written != bytes.count
        if written == bytes.count { gesturesBlockedWriteCount += 1 }
    }

    /// Hands the trigger to the reader thread (issue #282). Nothing happens if it did not change. Never blocks: a
    /// write that does not go through is sent again by the next call. Before the start the value is only stored.
    public func setTrigger(_ trigger: GestureTrigger) {
        if probeWriteIsPending { sendShellProbe() }
        if cancelWriteIsPending { cancelKeyStroke() }
        guard trigger != self.trigger || triggerWriteIsPending else { return }
        self.trigger = trigger
        guard let control = controlPipe else { return }
        let bytes = ReaderControlDecoder.encode(.trigger(ReaderTriggerSpec(trigger)))
        let written = bytes.withUnsafeBytes { Glibc.write(control.write, $0.baseAddress, $0.count) }
        triggerWriteIsPending = written != bytes.count
        if written == bytes.count { triggerWriteCount += 1 }
    }

    /// Sends one key event of the trigger to the reader thread (issue #282). Never blocks: a full pipe drops the
    /// event and counts it.
    public func sendKeyInput(_ input: TriggerKeyInput) {
        // Before the input: sent after it, the cancel would end the stroke this input starts.
        if cancelWriteIsPending { cancelKeyStroke() }
        guard let control = controlPipe else { return }
        let bytes = ReaderControlDecoder.encode(.keyInput(input))
        let written = bytes.withUnsafeBytes { Glibc.write(control.write, $0.baseAddress, $0.count) }
        if written == bytes.count {
            keyInputWriteCount += 1
        } else {
            droppedKeyInputs += 1
        }
    }

    public func start() throws(GestureInputError) {
        if stopPipe != nil {
            if isRunning { return }
            stop()
        }
        // Fail early and visibly when mirroring is impossible; reading alone would only look broken.
        if grabsDevices, access("/dev/uinput", W_OK) != 0 { throw .eventHookUnavailable }

        var descriptors: [Int32] = [0, 0]
        guard pipe(&descriptors) == 0 else { throw .eventHookUnavailable }
        // pipe2 is not exposed to Swift (it needs _GNU_SOURCE), so close-on-exec is set separately.
        for descriptor in descriptors { _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC) }
        let pipeEnds = (read: descriptors[0], write: descriptors[1])

        // The control pipe of issue #177: both ends non-blocking, so neither side can ever wait on the other.
        var controlDescriptors: [Int32] = [0, 0]
        guard pipe(&controlDescriptors) == 0 else {
            _ = Glibc.close(pipeEnds.read)
            _ = Glibc.close(pipeEnds.write)
            throw .eventHookUnavailable
        }
        for descriptor in controlDescriptors {
            _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
            let flags = fcntl(descriptor, F_GETFL)
            _ = fcntl(descriptor, F_SETFL, flags | O_NONBLOCK)
        }
        let controlEnds = (read: controlDescriptors[0], write: controlDescriptors[1])

        let handler = onStrokeEnd
        let progressHandler = onStrokeProgress
        let trailHandler = onTrailTick
        let blockedPressHandler = onBlockedPress
        generation += 1
        let startedGeneration = generation
        let loopConfiguration = ReaderLoopConfiguration(
            stopReadFD: pipeEnds.read,
            controlReadFD: controlEnds.read,
            recognizer: recognizerConfiguration,
            trigger: trigger,
            gesturesBlocked: gesturesBlocked,
            modifierProbeKind: modifierProbeKind,
            shellProbe: modifierProbeKind == .shell ? duplicateOfShellProbe() : nil,
            grabsDevices: grabsDevices,
            log: log,
            onStrokeEnd: { end in Task { @MainActor in handler(end) } },
            reportsProgress: reportsProgress,
            onStrokeProgress: { progress in Task { @MainActor in progressHandler(progress) } },
            onTrailTick: { Task { @MainActor in trailHandler() } },
            onBlockedPress: { Task { @MainActor in blockedPressHandler() } },
            onExit: { [weak self] in
                Task { @MainActor in self?.readerDidExit(generation: startedGeneration) }
            }
        )
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            var loop = EvdevReaderLoop(configuration: loopConfiguration)
            loop.run()
            done.signal()
        }
        thread.name = "gesto.evdev-reader"
        thread.start()

        stopPipe = pipeEnds
        controlPipe = controlEnds
        controlWriteIsPending = false
        gesturesBlockedWriteIsPending = false
        startedWithBlock = gesturesBlocked
        probeWriteIsPending = false
        cancelWriteIsPending = false
        finished = done
        readerEnded = false
    }

    private func readerDidExit(generation exited: Int) {
        guard exited == generation, stopPipe != nil else { return }
        readerEnded = true
        log("the evdev reader stopped on its own; Gesto no longer serves the mouse")
        onReaderStopped?()
    }

    public func stop() {
        _ = stopAndReportTimeout()
    }

    /// Stops the reader thread. Returns `false` if it did not finish within the timeout; the process
    /// exit then releases the grabs. A source that was never started counts as stopped.
    @discardableResult
    func stopAndReportTimeout() -> Bool {
        guard let pipeEnds = stopPipe, let done = finished else { return true }
        generation += 1
        var byte: UInt8 = 1
        _ = Glibc.write(pipeEnds.write, &byte, 1)
        let stopped = done.wait(timeout: .now() + Self.stopTimeoutSeconds) == .success
        if !stopped {
            // The process exit will release the grabs; keep the read end open so the thread never polls a closed fd.
            log("reader thread did not stop in time")
        }
        _ = Glibc.close(pipeEnds.write)
        if stopped { _ = Glibc.close(pipeEnds.read) }
        if let control = controlPipe {
            _ = Glibc.close(control.write)
            // Like the stop pipe's read end: a reader that did not stop in time must not poll a closed fd.
            if stopped { _ = Glibc.close(control.read) }
        }
        controlPipe = nil
        stopPipe = nil
        finished = nil
        readerEnded = false
        return stopped
    }
}
#endif
