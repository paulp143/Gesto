#if os(Linux)
import Foundation
import Glibc
import GestoLinuxKit

public extension LinuxInputPermission.Probe {
    /// access(2) on `/dev/uinput`, the Gesto udev rule and any `/dev/input/event*` node (read).
    static let system = LinuxInputPermission.Probe(facts: { SystemAccess.facts() })
}

/// The access checks behind `LinuxInputPermission.Probe.system`; also used by the settings window.
public enum SystemAccess {
    public static func facts() -> LinuxAccessFacts {
        LinuxAccessFacts(
            uinputExists: access("/dev/uinput", F_OK) == 0,
            uinputWritable: access("/dev/uinput", W_OK) == 0,
            ruleInstalled: access(LinuxAccessSetup.rulePath, F_OK) == 0,
            anyEventNodeReadable: anyEventNodeReadable()
        )
    }

    private static func anyEventNodeReadable() -> Bool {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: "/dev/input") else { return false }
        return names.contains { EventNodeName.isEventNode($0) && access("/dev/input/\($0)", R_OK) == 0 }
    }
}

enum MonotonicClock {
    /// clock_gettime(CLOCK_MONOTONIC) in microseconds. The evdev devices use the same clock
    /// (EVIOCSCLOCKID), so the difference to an event timestamp is Gesto's added latency.
    static func nowMicroseconds() -> Int {
        var time = timespec()
        clock_gettime(CLOCK_MONOTONIC, &time)
        return time.tv_sec * 1_000_000 + time.tv_nsec / 1000
    }
}
#endif
