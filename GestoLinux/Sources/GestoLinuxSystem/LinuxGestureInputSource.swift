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

    private let configuration: RecognizerConfiguration
    private let grabsDevices: Bool
    private let log: @Sendable (String) -> Void
    private let reportsProgress: Bool
    private let onStrokeProgress: @MainActor @Sendable (StrokeProgress) -> Void
    private let onStrokeEnd: @MainActor @Sendable (StrokeEnd) -> Void

    /// Called on the main actor when the reader thread ended on its own (not after `stop()`), for
    /// example after a failed `poll`. Not unit-tested: such an end needs a fatal kernel error that
    /// Docker cannot produce; the stop-generation check in `readerDidExit` keeps it quiet on `stop()`.
    public var onReaderStopped: (@MainActor () -> Void)?

    private var stopPipe: (read: Int32, write: Int32)?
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
        log: @escaping @Sendable (String) -> Void,
        onStrokeProgress: @escaping @MainActor @Sendable (StrokeProgress) -> Void,
        onStrokeEnd: @escaping @MainActor @Sendable (StrokeEnd) -> Void
    ) {
        self.configuration = configuration
        self.grabsDevices = grabsDevices
        self.reportsProgress = reportsProgress
        self.log = log
        self.onStrokeProgress = onStrokeProgress
        self.onStrokeEnd = onStrokeEnd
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

        let handler = onStrokeEnd
        let progressHandler = onStrokeProgress
        generation += 1
        let startedGeneration = generation
        let loopConfiguration = ReaderLoopConfiguration(
            stopReadFD: pipeEnds.read,
            recognizer: configuration,
            grabsDevices: grabsDevices,
            log: log,
            onStrokeEnd: { end in Task { @MainActor in handler(end) } },
            reportsProgress: reportsProgress,
            onStrokeProgress: { progress in Task { @MainActor in progressHandler(progress) } },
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
        stopPipe = nil
        finished = nil
        readerEnded = false
        return stopped
    }
}
#endif
