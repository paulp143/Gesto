#if os(Linux)
import CLinuxInput
import Glibc
import GestoLinuxKit

/// Watches a directory for new or changed entries; used on `/dev/input` for hotplug and, through
/// `MainQueueInotify`, for rights and settings changes.
///
/// Not `Sendable`: lives on the reader thread.
final class InotifyWatcher {
    let fd: Int32
    private var isOpen = true
    private var buffer = [UInt8](repeating: 0, count: 4096)

    /// `inotify_init1(IN_NONBLOCK | IN_CLOEXEC)`, watching `mask` (default `IN_CREATE | IN_ATTRIB`).
    /// `nil` on failure.
    init?(directory: String, mask: UInt32 = UInt32(IN_CREATE | IN_ATTRIB)) {
        let fd = inotify_init1(Int32(IN_NONBLOCK | IN_CLOEXEC))
        guard fd >= 0 else { return nil }
        guard inotify_add_watch(fd, directory, mask) >= 0 else {
            _ = Glibc.close(fd)
            return nil
        }
        self.fd = fd
    }

    deinit {
        close()
    }

    /// Adds another watch to the same descriptor. `false` if `inotify_add_watch` fails.
    func addWatch(_ path: String, mask: UInt32) -> Bool {
        inotify_add_watch(fd, path, mask) >= 0
    }

    /// Drains everything that is pending.
    func readEvents() -> [InotifyEvent] {
        var events: [InotifyEvent] = []
        while true {
            let count = buffer.withUnsafeMutableBytes { Glibc.read(fd, $0.baseAddress, $0.count) }
            guard count > 0 else { break }
            buffer.withUnsafeBytes { events += InotifyEventParser.parse(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
        }
        return events
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        _ = Glibc.close(fd)
    }
}
#endif
