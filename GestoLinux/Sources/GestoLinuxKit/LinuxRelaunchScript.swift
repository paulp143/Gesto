/// The shell script that finishes a Linux self-update (issue #206). Gesto swaps the install folder while it runs;
/// this script waits until the old Gesto has released its instance lock (that is, has quit), removes the work
/// folder that now holds the old version, and starts the new Gesto. It runs detached (`setsid`), so it outlives
/// the helper and the daemon.
///
/// The script is fixed text with four positional arguments and refuses any argument of the wrong shape before it
/// does anything: nothing the update archive contains ever reaches a command line.
public enum LinuxRelaunchScript {
    /// Work folders are created next to the install folder with this prefix and six random characters.
    public static let workDirectoryPrefix = ".gesto-update-"

    /// The longest wait for the old Gesto to quit, in seconds. The script accepts 1 to 999.
    public static let maximumWaitSeconds = 60

    /// `true` for the prefix followed by exactly six of `[A-Za-z0-9]` (what `mkdtemp` makes).
    public static func isWorkDirectoryName(_ name: String) -> Bool {
        guard name.hasPrefix(workDirectoryPrefix) else { return false }
        let suffix = name.dropFirst(workDirectoryPrefix.count)
        return suffix.utf8.count == 6 && suffix.utf8.allSatisfy { byte in
            (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
                || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z"))
                || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z"))
        }
    }

    /// Arguments: 1 the lock file, 2 the new `bin/gesto`, 3 the work folder, 4 the maximum wait in seconds.
    public static let text = """
    set -u
    case "$1" in /*/gesto.lock) ;; *) exit 2 ;; esac
    case "$2" in /*/bin/gesto) ;; *) exit 2 ;; esac
    case "$3" in /*/.gesto-update-??????) ;; *) exit 2 ;; esac
    case "$4" in [1-9]|[1-9][0-9]|[1-9][0-9][0-9]) ;; *) exit 2 ;; esac
    case "$2" in "$3"/*) exit 2 ;; esac
    exec 9<>"$1" || exit 1
    /usr/bin/flock -w "$4" 9 || exit 1
    exec 9>&-
    /bin/rm -rf -- "$3"
    exec "$2" </dev/null
    """
}
