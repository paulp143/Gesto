#if os(Linux)
import Glibc
import GestoLinuxKit

/// inotify watches whose events arrive on the main actor (rights, settings). Off the hot path: the
/// evdev reader keeps its own watcher on its thread.
@MainActor
final class MainQueueInotify {
    private let watcher: InotifyWatcher
    private var source: MainQueueReadSource?

    /// `nil` if the first watch could not be added; further watches that fail are skipped.
    init?(watches: [(path: String, mask: UInt32)], onEvents: @escaping @MainActor ([InotifyEvent]) -> Void) {
        guard let first = watches.first, let watcher = InotifyWatcher(directory: first.path, mask: first.mask) else {
            return nil
        }
        for watch in watches.dropFirst() {
            _ = watcher.addWatch(watch.path, mask: watch.mask)
        }
        self.watcher = watcher
        source = MainQueueReadSource(
            fileDescriptor: watcher.fd,
            onReadable: { [weak self] in
                guard let self else { return }
                let events = self.watcher.readEvents()
                if !events.isEmpty { onEvents(events) }
            },
            onCancelled: { watcher.close() }
        )
    }

    /// Adds a watch later, for example once `/dev/uinput` appeared.
    @discardableResult
    func addWatch(_ path: String, mask: UInt32) -> Bool {
        watcher.addWatch(path, mask: mask)
    }

    /// Idempotent. The descriptor is closed once the read source is cancelled, not before.
    func stop() {
        source?.cancel()
        source = nil
    }
}
#endif
