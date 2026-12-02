import Foundation

/// Relaunches Gesto after an update (issue #195). An inline `/bin/sh` script, never a file inside the bundle
/// that is being replaced. It waits for Gesto to quit by reading its stdin until end of file: Gesto holds the
/// write end of that pipe and the kernel closes it when the process ends, so nothing polls. Then it removes the
/// work directory (which holds the old app after the swap) and opens the new app. Paths reach the script only as
/// positional parameters and are quoted wherever they are used, so they are never interpreted.
enum RelaunchHelper {
    struct Arguments: Sendable, Equatable {
        let processIdentifier: Int32
        let appURL: URL
        let workDirectory: URL
        let openTool: URL
        /// How long the helper waits for Gesto to end after the end of file, in tenths of a second.
        let maximumWaitTenths: Int

        init(processIdentifier: Int32, appURL: URL, workDirectory: URL, openTool: URL, maximumWaitTenths: Int = 100) {
            self.processIdentifier = processIdentifier
            self.appURL = appURL
            self.workDirectory = workDirectory
            self.openTool = openTool
            self.maximumWaitTenths = maximumWaitTenths
        }
    }

    /// Parameters: `$1` process identifier of Gesto, `$2` the app to open, `$3` the work directory to remove,
    /// `$4` the tool that opens the app, `$5` the longest wait for Gesto to end, in tenths of a second (100 if
    /// missing). Exit status: 2 for an argument that must not be acted on, 1 if Gesto is still running when the
    /// wait is over. The checks come first, so a bad argument fails before anything waits.
    ///
    /// `rm -rf` is the dangerous line, so the work directory must have the shape `FileManager` gives an
    /// `.itemReplacementDirectory` (below a `TemporaryItems` folder), and must not be the app or a folder that holds
    /// it. Anything else is refused, whatever a later change in the Swift code passes in.
    ///
    /// The loop after the end of file is only a guard for an end of file that comes before the process is gone;
    /// normally it runs zero times.
    static let script = """
    case "$1" in ""|*[!0-9]*) exit 2 ;; esac
    case "$2" in /*.app) ;; *) exit 2 ;; esac
    case "$3" in /*/TemporaryItems/?*) ;; *) exit 2 ;; esac
    case "$2" in "$3"|"$3"/*) exit 2 ;; esac
    limit="${5:-100}"
    case "$limit" in ""|*[!0-9]*) exit 2 ;; esac
    cat >/dev/null
    i=0
    while kill -0 "$1" 2>/dev/null && [ "$i" -lt "$limit" ]; do sleep 0.1; i=$((i+1)); done
    kill -0 "$1" 2>/dev/null && exit 1
    /bin/rm -rf -- "$3"
    exec "$4" "$2"
    """

    /// Starts `/bin/sh -c script gesto-relaunch <pid> <app> <workDirectory> <openTool>` with stdin at a pipe and
    /// stdout and stderr at /dev/null. Returns the write end of the pipe: the caller keeps it open until Gesto
    /// exits. `Process` starts the child with every other descriptor closed, so the child does not hold the
    /// write end itself, which would keep it from ever seeing the end of file.
    static func launch(_ arguments: Arguments) throws -> FileHandle {
        let pipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", script, "gesto-relaunch",
            String(arguments.processIdentifier), arguments.appURL.path, arguments.workDirectory.path, arguments.openTool.path,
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
