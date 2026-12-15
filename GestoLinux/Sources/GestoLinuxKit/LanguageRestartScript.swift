/// The shell script that starts Gesto again after a language change (issue #262). It waits until the old daemon has
/// released its instance lock (that is, has quit on SIGTERM), then starts the daemon. It runs detached (`setsid`),
/// so it outlives the settings window.
///
/// Fixed text with three positional arguments; it refuses any argument of the wrong shape before it does anything.
public enum LanguageRestartScript {
    /// The longest wait for the old daemon to quit, in seconds. The script accepts 1 to 999.
    public static let maximumWaitSeconds = 30

    /// Arguments: 1 the lock file, 2 the daemon (`bin/gesto`), 3 the longest wait in seconds.
    public static let text = """
    set -u
    case "$1" in /*/gesto.lock) ;; *) exit 2 ;; esac
    case "$2" in /*/bin/gesto) ;; *) exit 2 ;; esac
    case "$3" in [1-9]|[1-9][0-9]|[1-9][0-9][0-9]) ;; *) exit 2 ;; esac
    exec 9<>"$1" || exit 1
    /usr/bin/flock -w "$3" 9 || exit 1
    exec 9>&-
    exec "$2" </dev/null
    """
}
