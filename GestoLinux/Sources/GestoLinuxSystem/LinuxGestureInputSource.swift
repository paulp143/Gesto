#if os(Linux)
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// evdev/uinput implementation of GestoCore's input hook.
///
/// `start()` spawns the reader thread (`EvdevReaderLoop`); finished strokes hop once to the main
/// actor through `onStrokeEnd`. `stop()` wakes the thread through a pipe and waits for it.
@MainActor
public final class LinuxGestureInputSource: GestureInputSource {
    private static let stopTimeoutSeconds = 2.0

    private let configuration: RecognizerConfiguration
    private let grabsDevices: Bool
    private let log: @Sendable (String) -> Void
    private let onStrokeEnd: @MainActor @Sendable (StrokeEnd) -> Void

    private var stopPipe: (read: Int32, write: Int32)?
    private var finished: DispatchSemaphore?
    public private(set) var isRunning = false

    public init(
        configuration: RecognizerConfiguration,
        grabsDevices: Bool,
        log: @escaping @Sendable (String) -> Void,
        onStrokeEnd: @escaping @MainActor @Sendable (StrokeEnd) -> Void
    ) {
        self.configuration = configuration
        self.grabsDevices = grabsDevices
        self.log = log
        self.onStrokeEnd = onStrokeEnd
    }

    public func start() throws(GestureInputError) {
        guard !isRunning else { return }
        // Fail early and visibly when mirroring is impossible; reading alone would only look broken.
        if grabsDevices, access("/dev/uinput", W_OK) != 0 { throw .eventHookUnavailable }

        var descriptors: [Int32] = [0, 0]
        guard pipe(&descriptors) == 0 else { throw .eventHookUnavailable }
        // pipe2 is not exposed to Swift (it needs _GNU_SOURCE), so close-on-exec is set separately.
        for descriptor in descriptors { _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC) }
        let pipeEnds = (read: descriptors[0], write: descriptors[1])

        let handler = onStrokeEnd
        let loopConfiguration = ReaderLoopConfiguration(
            stopReadFD: pipeEnds.read,
            recognizer: configuration,
            grabsDevices: grabsDevices,
            log: log,
            onStrokeEnd: { end in Task { @MainActor in handler(end) } }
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
        isRunning = true
    }

    public func stop() {
        guard isRunning, let pipeEnds = stopPipe, let done = finished else { return }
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
        isRunning = false
    }
}
#endif
