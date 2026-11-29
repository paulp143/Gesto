#if os(Linux)
import Glibc
import GestoLinuxKit

/// Reports possible access changes (issue #171) without polling: udev applies the new ACLs to the
/// device nodes (`IN_ATTRIB`), `/dev/uinput` may appear once the module loads, and the rule file is
/// created or removed in `/etc/udev/rules.d`.
@MainActor
final class LinuxPermissionObserver {
    private let log: @Sendable (String) -> Void
    private var inotify: MainQueueInotify?
    private var watchesUInput = false

    init(log: @escaping @Sendable (String) -> Void) {
        self.log = log
    }

    /// For `LinuxInputPermission.init(observe:)`. Replaces a previous observation.
    func observe(_ onChange: @escaping @MainActor () -> Void) {
        stop()
        watchesUInput = access("/dev/uinput", F_OK) == 0
        var watches: [(path: String, mask: UInt32)] = [
            ("/dev/input", UInt32(IN_ATTRIB | IN_CREATE)),
            ("/etc/udev/rules.d", UInt32(IN_CREATE | IN_MOVED_TO | IN_CLOSE_WRITE | IN_DELETE)),
        ]
        watches.append(watchesUInput ? ("/dev/uinput", UInt32(IN_ATTRIB)) : ("/dev", UInt32(IN_CREATE)))
        inotify = MainQueueInotify(watches: watches) { [weak self] events in
            guard let self else { return }
            guard events.contains(where: { Self.isRelevant($0) }) else { return }
            if !self.watchesUInput, access("/dev/uinput", F_OK) == 0 {
                self.watchesUInput = self.inotify?.addWatch("/dev/uinput", mask: UInt32(IN_ATTRIB)) ?? false
            }
            onChange()
        }
        if inotify == nil {
            log("cannot watch /dev/input; restart Gesto after setting up the rights")
        }
    }

    /// Idempotent.
    func stop() {
        inotify?.stop()
        inotify = nil
    }

    /// Events of the watched file itself have no name; directory events are filtered by name.
    nonisolated static func isRelevant(_ event: InotifyEvent) -> Bool {
        if event.mask & UInt32(IN_Q_OVERFLOW) != 0 { return true }
        return event.name.isEmpty
            || event.name == "uinput"
            || EventNodeName.isEventNode(event.name)
            || event.name == LinuxAccessSetup.ruleFileName
    }
}
#endif
