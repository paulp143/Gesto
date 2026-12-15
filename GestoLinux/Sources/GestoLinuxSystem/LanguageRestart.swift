#if os(Linux)
import Foundation
import Glibc
import GestoLinuxKit

/// "Restart now" in the language section (issue #262): ends the running daemon and starts it again, so that the
/// daemon and the agent it launches use the new language. The settings window restarts itself afterwards.
public enum LanguageRestart {
    public enum Outcome: Equatable, Sendable {
        /// The daemon was asked to quit and the restart script runs.
        case daemonRestarting
        /// No daemon was running: only the settings window restarts.
        case noDaemon
        /// The script could not be started or the signal failed; nothing was ended.
        case failed
    }

    /// 1. pid = `DaemonLockProbe.holder`; nil means `.noDaemon`.
    /// 2. `/proc/<pid>/exe` must resolve to `daemonExecutable`; otherwise `.failed` (a stranger is never signalled).
    /// 3. Start the script detached (`setsid`); failure means `.failed`.
    /// 4. `kill(pid, SIGTERM)`; failure means `.failed` (the script then waits in vain and ends after its limit).
    public static func restartDaemon(lockFile: String, daemonExecutable: String) -> Outcome {
        restartDaemon(lockFile: lockFile, daemonExecutable: daemonExecutable, procLocksPath: "/proc/locks")
    }

    static func restartDaemon(lockFile: String, daemonExecutable: String, procLocksPath: String) -> Outcome {
        guard let pid = DaemonLockProbe.holder(lockFile: lockFile, procLocksPath: procLocksPath) else { return .noDaemon }
        guard let running = resolved("/proc/\(pid)/exe"), let expected = resolved(daemonExecutable),
              running == expected else { return .failed }
        guard startScript(lockFile: lockFile, daemonExecutable: daemonExecutable) else { return .failed }
        return kill(pid, SIGTERM) == 0 ? .daemonRestarting : .failed
    }

    /// Replaces the settings process with a fresh one (`execv` of `executablePath`, no arguments). The environment
    /// stays, because `execv` takes `environ`. Returns only on failure.
    public static func reexecSettings(executablePath: String) {
        var argv: [UnsafeMutablePointer<CChar>?] = [strdup(executablePath), nil]
        execv(executablePath, &argv)
        for pointer in argv { free(pointer) }
    }

    private static func resolved(_ path: String) -> String? {
        guard let result = realpath(path, nil) else { return nil }
        defer { free(result) }
        return String(cString: result)
    }

    /// `/usr/bin/setsid /bin/sh -c <script> gesto-language-restart <lock> <daemon> <wait>`, with stdin, stdout and
    /// stderr at /dev/null. The environment is the one of the settings window without the GTK overrides that a user
    /// may have set for a single run (the same two variables as `LinuxRelaunchHelper`).
    private static func startScript(lockFile: String, daemonExecutable: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/setsid")
        process.arguments = [
            "/bin/sh", "-c", LanguageRestartScript.text, "gesto-language-restart",
            lockFile, daemonExecutable, String(LanguageRestartScript.maximumWaitSeconds),
        ]
        process.environment = ProcessInfo.processInfo.environment.filter { $0.key != "GSK_RENDERER" && $0.key != "GDK_BACKEND" }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            return true
        } catch {
            return false
        }
    }
}
#endif
