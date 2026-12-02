import Foundation
import os

/// Runs a command-line tool and waits for it through `terminationHandler`, so nothing polls (issue #194). It
/// is used for `/usr/bin/ditto` only, with fixed arguments and paths that Gesto made itself.
enum ProcessRunner {
    /// What the cancellation handler and the start of the process need to agree on.
    private struct State {
        var cancelled = false
        /// True between a successful launch and the termination handler.
        var running = false
    }

    /// Runs `executable` with `arguments`, stdin, stdout and stderr at /dev/null, and returns its exit status.
    /// Cancelling the calling task terminates the process and throws `CancellationError`; a task that is already
    /// cancelled starts nothing. Throws the launch error if the tool cannot be started.
    static func run(_ executable: URL, arguments: [String]) async throws -> Int32 {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let state = OSAllocatedUnfairLock(initialState: State())
        let status = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, any Error>) in
                process.terminationHandler = { finished in
                    state.withLock { $0.running = false }
                    continuation.resume(returning: finished.terminationStatus)
                }
                guard !state.withLock({ $0.cancelled }) else {
                    process.terminationHandler = nil
                    continuation.resume(throwing: CancellationError())
                    return
                }
                do {
                    try process.run()
                } catch {
                    process.terminationHandler = nil
                    continuation.resume(throwing: error)
                    return
                }
                // `terminate()` on a process that was never launched raises an Objective-C exception, so it is
                // only called once the launch has succeeded. A cancel that came in meanwhile is handled here.
                let cancelledMeanwhile = state.withLock { state -> Bool in
                    state.running = true
                    return state.cancelled
                }
                if cancelledMeanwhile { process.terminate() }
            }
        } onCancel: {
            let shouldTerminate = state.withLock { state -> Bool in
                state.cancelled = true
                return state.running
            }
            if shouldTerminate { process.terminate() }
        }
        try Task.checkCancellation()
        return status
    }
}
