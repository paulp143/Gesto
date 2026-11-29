#if os(Linux)
import CGestoGtk
import Foundation
import Glibc
import GestoLinuxKit

/// Reports file system events to the GLib main loop (issue #172): an inotify descriptor watched by GLib,
/// so the window learns about changes without a timer. Lives as long as the process; the descriptor is
/// closed with the object.
final class InotifyListener {
    private let descriptor: Int32
    private let handler: ([InotifyEvent]) -> Void
    private var buffer = [UInt8](repeating: 0, count: 4096)

    /// `nil` if no watch could be added. Watches that fail (a path that does not exist) are skipped.
    init?(watches: [(path: String, mask: UInt32)], handler: @escaping ([InotifyEvent]) -> Void) {
        let descriptor = inotify_init1(Int32(IN_NONBLOCK | IN_CLOEXEC))
        guard descriptor >= 0 else { return nil }
        var added = 0
        for watch in watches where inotify_add_watch(descriptor, watch.path, watch.mask) >= 0 {
            added += 1
        }
        guard added > 0 else {
            _ = close(descriptor)
            return nil
        }
        self.descriptor = descriptor
        self.handler = handler
        let context = Unmanaged.passRetained(self).toOpaque()
        _ = gesto_watch_fd(descriptor, { context, value in
            guard let context, value == 1 else { return }
            Unmanaged<InotifyListener>.fromOpaque(context).takeUnretainedValue().drain()
        }, context, { context in
            if let context { Unmanaged<InotifyListener>.fromOpaque(context).release() }
        })
    }

    deinit {
        _ = close(descriptor)
    }

    private func drain() {
        var events: [InotifyEvent] = []
        while true {
            let count = buffer.withUnsafeMutableBytes { Glibc.read(descriptor, $0.baseAddress, $0.count) }
            guard count > 0 else { break }
            buffer.withUnsafeBytes { events += InotifyEventParser.parse(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
        }
        if !events.isEmpty { handler(events) }
    }
}
#endif
