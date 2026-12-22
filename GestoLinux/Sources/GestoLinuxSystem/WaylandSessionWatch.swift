#if os(Linux)
import Glibc
import GestoLinuxKit

/// Notices the end of the Wayland session: a connection to the compositor that never sends anything ends when the
/// compositor does. The extension cannot tell this, because a locked screen disables it too.
@MainActor
final class WaylandSessionWatch {
    private var source: MainQueueReadSource?

    /// `nil` without a compositor to connect to. `onEnd` runs at most once.
    init?(environment: [String: String], onEnd: @escaping @MainActor () -> Void) {
        guard let path = Self.socketPath(environment: environment),
              let descriptor = UnixDomainSocket.connect(path: path) else { return nil }
        source = MainQueueReadSource(
            fileDescriptor: descriptor,
            onReadable: { [weak self] in
                guard Self.hasEnded(descriptor), let self, self.source != nil else { return }
                self.stop()
                onEnd()
            },
            onCancelled: { _ = close(descriptor) }
        )
    }

    /// Idempotent.
    func stop() {
        source?.cancel()
        source = nil
    }

    /// Where libwayland looks for the compositor: an absolute `WAYLAND_DISPLAY`, else that name (default
    /// `wayland-0`) in `XDG_RUNTIME_DIR`.
    static func socketPath(environment: [String: String]) -> String? {
        let name = environment["WAYLAND_DISPLAY"].flatMap { $0.isEmpty ? nil : $0 } ?? "wayland-0"
        if name.hasPrefix("/") { return name }
        guard var folder = environment["XDG_RUNTIME_DIR"], folder.hasPrefix("/") else { return nil }
        while folder.count > 1, folder.hasSuffix("/") { folder.removeLast() }
        return folder + "/" + name
    }

    /// Reads away whatever is there; `true` at the end of the stream or on an error.
    private static func hasEnded(_ descriptor: Int32) -> Bool {
        var buffer = [UInt8](repeating: 0, count: 256)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            if count > 0 { continue }
            if count == 0 { return true }
            if errno == EINTR { continue }
            return errno != EAGAIN && errno != EWOULDBLOCK
        }
    }
}
#endif
