import Foundation

/// Starts Gesto again after it quits (issue #262, language change). The same technique as `RelaunchHelper` (stdin
/// pipe: the helper reads until end of file, which the kernel delivers when Gesto ends, so nothing polls), but it
/// removes nothing: it only opens the app again. An inline `/bin/sh` script; paths reach it only as positional
/// parameters and are quoted wherever they are used.
enum AppRelaunch {
    struct Arguments: Sendable, Equatable {
        let processIdentifier: Int32
        let appURL: URL
        let openTool: URL
        /// How long the helper waits for Gesto to end after the end of file, in tenths of a second.
        let maximumWaitTenths: Int

        init(
            processIdentifier: Int32,
            appURL: URL,
            openTool: URL = URL(fileURLWithPath: "/usr/bin/open"),
            maximumWaitTenths: Int = 100
        ) {
            self.processIdentifier = processIdentifier
            self.appURL = appURL
            self.openTool = openTool
            self.maximumWaitTenths = maximumWaitTenths
        }
    }

    /// Parameters: `$1` process identifier of Gesto, `$2` the app to open (an absolute path ending in `.app`), `$3` the
    /// tool that opens it (an absolute path), `$4` the longest wait for Gesto to end, in tenths of a second (100 if
    /// missing). Exit status: 2 for an argument that must not be acted on (checked first, so a bad argument fails
    /// before anything waits), 1 if Gesto is still running when the wait is over.
    static let script = """
    case "$1" in ""|*[!0-9]*) exit 2 ;; esac
    case "$2" in /*.app) ;; *) exit 2 ;; esac
    case "$3" in /*) ;; *) exit 2 ;; esac
    limit="${4:-100}"
    case "$limit" in ""|*[!0-9]*) exit 2 ;; esac
    cat >/dev/null
    i=0
    while kill -0 "$1" 2>/dev/null && [ "$i" -lt "$limit" ]; do sleep 0.1; i=$((i+1)); done
    kill -0 "$1" 2>/dev/null && exit 1
    exec "$3" "$2"
    """

    /// Starts `/bin/sh -c script gesto-relaunch <pid> <app> <openTool> <wait>` with stdin at a pipe and stdout and stderr
    /// at /dev/null. Returns the write end of the pipe: the caller keeps it open until Gesto exits. `Process` starts
    /// the child with every other descriptor closed, so the child does not hold the write end itself.
    static func launch(_ arguments: Arguments) throws -> FileHandle {
        let pipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", script, "gesto-relaunch",
            String(arguments.processIdentifier), arguments.appURL.path, arguments.openTool.path,
            String(arguments.maximumWaitTenths),
        ]
        process.standardInput = pipe
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        try? pipe.fileHandleForReading.close()
        return pipe.fileHandleForWriting
    }
}
