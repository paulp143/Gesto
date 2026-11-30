#if os(Linux)
import Foundation

/// Starts programs the daemon does not wait for, such as the settings window (issue #172). A started
/// program goes on when the daemon ends.
@MainActor
public final class ProcessLauncher {
    private let log: @Sendable (String) -> Void
    /// Kept until the program ended, so Foundation can reap it.
    private var running: [ObjectIdentifier: Process] = [:]

    public init(log: @escaping @Sendable (String) -> Void) {
        self.log = log
    }

    public func launchDetached(_ path: String, arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let key = ObjectIdentifier(process)
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor in self?.running[key] = nil }
        }
        do {
            try process.run()
            running[key] = process
        } catch {
            log("cannot start \(path): \(error)")
        }
    }
}
#endif
