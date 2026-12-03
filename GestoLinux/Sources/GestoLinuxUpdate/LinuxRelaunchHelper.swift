#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit

/// Starts `LinuxRelaunchScript` detached from the update helper (issue #206).
public enum LinuxRelaunchHelper {
    public struct Arguments: Sendable, Equatable {
        public let lockFile: String
        public let gestoExecutable: String
        public let workDirectory: String
        public let maximumWaitSeconds: Int

        public init(lockFile: String, gestoExecutable: String, workDirectory: String, maximumWaitSeconds: Int) {
            self.lockFile = lockFile
            self.gestoExecutable = gestoExecutable
            self.workDirectory = workDirectory
            self.maximumWaitSeconds = maximumWaitSeconds
        }
    }

    /// Runs the script through `/usr/bin/setsid`, so it has its own session and survives the helper. Does not wait
    /// for it. Throws `UpdateInstallFailure.installFailed` if it cannot be started.
    public static func launch(_ arguments: Arguments) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/setsid")
        process.arguments = [
            "/bin/sh", "-c", LinuxRelaunchScript.text, "gesto-relaunch",
            arguments.lockFile, arguments.gestoExecutable, arguments.workDirectory, String(arguments.maximumWaitSeconds),
        ]
        process.environment = environment(from: ProcessInfo.processInfo.environment)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw UpdateInstallFailure.installFailed
        }
    }

    /// The environment the new Gesto starts with: the one of the helper without the GTK overrides that a user
    /// may have set for a single run (`GSK_RENDERER`, `GDK_BACKEND`).
    static func environment(from environment: [String: String]) -> [String: String] {
        environment.filter { $0.key != "GSK_RENDERER" && $0.key != "GDK_BACKEND" }
    }
}
#endif
