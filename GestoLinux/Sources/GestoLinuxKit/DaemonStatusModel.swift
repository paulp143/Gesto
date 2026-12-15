import GestoCore
/// Whether the Gesto daemon holds its single-instance lock (issue #252).
public enum DaemonStatus: Equatable, Sendable {
    case running
    case notRunning
}

/// Texts and rules of the status row in General › Start (issue #252). Mirrors the other pane models.
public enum DaemonStatusModel {
    public static var runningText: String { Localization.text(de: "Gesto läuft", en: "Gesto is running") }
    public static var notRunningText: String { Localization.text(de: "Gesto läuft nicht", en: "Gesto is not running") }
    public static var startButtonTitle: String { Localization.text(de: "Starten", en: "Start") }
    /// One check after a start: the daemon takes its lock a moment after it was spawned (issue #252).
    public static let startCheckDelayMilliseconds: UInt32 = 500

    public static func statusText(_ status: DaemonStatus) -> String {
        switch status {
        case .running: return runningText
        case .notRunning: return notRunningText
        }
    }

    /// The start button is offered only while the daemon is not running.
    public static func showsStartButton(_ status: DaemonStatus) -> Bool {
        status == .notRunning
    }

    public static func spawnFailedText(executablePath: String) -> String {
        Localization.text(
            de: "Gesto konnte nicht gestartet werden. Starte \(executablePath) im Terminal, um die Meldung zu sehen.",
            en: "Gesto could not be started. Run \(executablePath) in a terminal to see the message."
        )
    }

    /// `nil` for exit code 0. Negative codes mean the process was ended by a signal.
    public static func exitText(code: Int, executablePath: String) -> String? {
        if code == 0 { return nil }
        if code < 0 {
            return Localization.text(de: "Gesto wurde unerwartet beendet. Starte \(executablePath) im Terminal, um die Meldung zu sehen.", en: "Gesto quit unexpectedly. Run \(executablePath) in a terminal to see the message.")
        }
        return Localization.text(de: "Gesto wurde beendet (Code \(code)). Starte \(executablePath) im Terminal, um die Meldung zu sehen.", en: "Gesto quit (code \(code)). Run \(executablePath) in a terminal to see the message.")
    }
}
