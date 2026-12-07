#if os(Linux)
import CGestoGtk
import Glibc
import GestoAgentProtocol
import GestoLinuxKit
import GestoLinuxSystem

/// The settings window's end of the update hub's socket (issue #208): reads the status lines and sends the
/// commands of the buttons. It connects when asked and never retries on its own, so a window of switches does not
/// wake up for an agent that is not there. Main thread only, driven by a GLib descriptor watch.
final class UpdateClient {
    private let socketPath: String?
    private let onStatus: (LinuxUpdateConnection) -> Void
    private var descriptor: Int32 = -1
    /// The GLib source of `descriptor`; `0` once GLib dropped it itself (hangup or error).
    private var source: UInt32 = 0
    private var splitter = LineSplitter()
    private var readBuffer = [UInt8](repeating: 0, count: 4096)

    /// `socketPath` is `nil` without `$XDG_RUNTIME_DIR`; the client then only reports `.unavailable`.
    init(socketPath: String?, onStatus: @escaping (LinuxUpdateConnection) -> Void) {
        self.socketPath = socketPath
        self.onStatus = onStatus
    }

    /// Connects if there is no connection yet. On failure the connection is reported as unavailable.
    func connectIfNeeded() {
        guard descriptor < 0 else { return }
        guard let socketPath, let connected = UnixDomainSocket.connect(path: socketPath) else {
            onStatus(.unavailable)
            return
        }
        descriptor = connected
        splitter = LineSplitter()
        let context = Unmanaged.passRetained(self).toOpaque()
        source = gesto_watch_fd(
            connected,
            { context, value in
                guard let context else { return }
                let client = Unmanaged<UpdateClient>.fromOpaque(context).takeUnretainedValue()
                if value == 1 {
                    client.readAvailable()
                } else {
                    // Hangup or error: GLib already removed the source.
                    client.source = 0
                    client.close(reportsUnavailable: true)
                }
            },
            context,
            { context in
                if let context { Unmanaged<UpdateClient>.fromOpaque(context).release() }
            }
        )
    }

    /// Sends a command to the hub; without a connection it is dropped (the buttons are off then).
    func send(_ command: UpdateCommand) {
        guard descriptor >= 0 else { return }
        if !UnixDomainSocket.sendLine(UpdateWireFormat.encode(command), on: descriptor) {
            close(reportsUnavailable: true)
        }
    }

    private func readAvailable() {
        while descriptor >= 0 {
            let count = readBuffer.withUnsafeMutableBytes { Glibc.read(descriptor, $0.baseAddress, $0.count) }
            if count > 0 {
                let lines = readBuffer.withUnsafeBytes { splitter.append(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
                for line in lines {
                    // A damaged line is dropped; the hub's next status is a whole one again.
                    if case .status(let status)? = UpdateWireFormat.decodeEvent(line) { onStatus(.connected(status)) }
                }
            } else if count == 0 {
                close(reportsUnavailable: true)
            } else if errno == EINTR {
                continue
            } else {
                if errno != EAGAIN && errno != EWOULDBLOCK { close(reportsUnavailable: true) }
                return
            }
        }
    }

    private func close(reportsUnavailable: Bool) {
        guard descriptor >= 0 else { return }
        let closing = descriptor
        descriptor = -1
        if source != 0 {
            gesto_source_remove(source)
            source = 0
        }
        _ = Glibc.close(closing)
        if reportsUnavailable { onStatus(.unavailable) }
    }
}
#endif
