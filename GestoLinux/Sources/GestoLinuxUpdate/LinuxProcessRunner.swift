#if os(Linux)
import Foundation
import Synchronization

/// Runs a command-line tool and waits for it through `terminationHandler`, so nothing polls (issue #206). It is
/// used for `gpgv`, `gzip`, `tar` and `timeout` with fixed arguments and paths that Gesto made itself.
enum LinuxProcessRunner {
    /// What the cancellation handler and the start of the process need to agree on.
    private struct State {
        var cancelled = false
        /// True between a successful launch and the termination handler.
        var running = false
    }

    /// How long a terminated process gets before it is killed. Reproduced in the Linux container: a child that
    /// swift-corelibs-foundation spawned can inherit a fully blocked signal mask, so SIGTERM stays pending and
    /// only SIGKILL ends it. Cancelling must not wait for such a process to finish on its own.
    private static let killGrace: Duration = .seconds(1)

    /// `Mutex` cannot be copied, so the closures share it through a class.
    private final class Shared: Sendable {
        let state = Mutex(State())
    }

    /// Asks the process to end and kills it if it is still running after `killGrace`.
    private static func stop(_ process: Process, shared: Shared) {
        process.terminate()
        Task.detached {
            try? await Task.sleep(for: killGrace)
            // The flag is cleared by the termination handler, so a process that ended is never signalled.
            shared.state.withLock { state in
                if state.running { _ = kill(process.processIdentifier, SIGKILL) }
            }
        }
    }

    /// Runs `executable` with `arguments` and exactly `environment`, stdin and stderr at /dev/null, and returns the
    /// exit status. `standardOutput` is a file that is created owner-only (0600) and truncated, or nil for
    /// /dev/null. Cancelling the calling task terminates the process and throws `CancellationError`; a task that
    /// is already cancelled starts nothing. Throws the launch error if the tool cannot be started.
    static func run(
        _ executable: String,
        arguments: [String],
        environment: [String: String],
        standardOutput: URL?
    ) async throws -> Int32 {
        try Task.checkCancellation()
        let output = try openOutput(standardOutput)
        defer { if standardOutput != nil { try? output.close() } }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let shared = Shared()
        let status = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, any Error>) in
                process.terminationHandler = { finished in
                    shared.state.withLock { $0.running = false }
                    continuation.resume(returning: finished.terminationStatus)
                }
                guard !shared.state.withLock({ $0.cancelled }) else {
                    process.terminationHandler = nil
                    continuation.resume(throwing: CancellationError())
                    return
                }
                // Set before the launch: a process that ends at once clears it in the handler, and nothing after the
                // launch may set it back, or a cancel would signal a process that is gone.
                shared.state.withLock { $0.running = true }
                do {
                    try process.run()
                } catch {
                    shared.state.withLock { $0.running = false }
                    process.terminationHandler = nil
                    continuation.resume(throwing: error)
                    return
                }
                // A cancel that came in during the launch: terminate only a process that is still running.
                let cancelledMeanwhile = shared.state.withLock { state in state.cancelled && state.running }
                if cancelledMeanwhile { stop(process, shared: shared) }
            }
        } onCancel: {
            let shouldTerminate = shared.state.withLock { state -> Bool in
                state.cancelled = true
                return state.running
            }
            if shouldTerminate { stop(process, shared: shared) }
        }
        try Task.checkCancellation()
        return status
    }

    private static func openOutput(_ url: URL?) throws -> FileHandle {
        guard let url else { return FileHandle.nullDevice }
        // Mode 0600 applies when the file is created; an existing file is truncated and tightened below.
        let descriptor = open(url.path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        _ = fchmod(descriptor, 0o600)
        return FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
    }
}
#endif
