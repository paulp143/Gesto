#if os(Linux)
import Glibc
import GestoAgentProtocol
import GestoLinuxKit

/// The daemon's socket for the GNOME Shell extension. The extension opens a main connection, which carries every
/// message, and then a probe connection that the hub hands on to the input reader.
///
/// Only a peer of the same user gets further than `accept`, and its first line has to be a `shell-hello` that
/// `ShellHandshake` accepts. There is at most one main connection; a newer valid one replaces it. The hub never
/// blocks: a full socket loses trail points and HUD updates, and anything else ends the connection, because the
/// extension would otherwise miss a change of state.
///
/// `onConnectionChange(false)` can come without an earlier `true`: the welcome itself may fail. `stop()` reports
/// nothing, not even `onProbe(nil)`; the owner closes its probe descriptor itself.
@MainActor
public final class ShellHub {
    private static let maximumPendingConnections = 2
    /// Accepts per wake-up of the listening socket, so a client that keeps connecting cannot keep the daemon here;
    /// the socket stays readable and brings the next wake-up.
    private static let maximumAcceptsPerWakeUp = 8

    @MainActor
    private final class Connection {
        let descriptor: Int32
        var splitter = LineSplitter()
        var source: MainQueueReadSource?
        /// A write that stopped halfway left a broken line; the next one starts with a newline.
        var needsLineBreak = false
        private(set) var isOpen = true

        init(descriptor: Int32) {
            self.descriptor = descriptor
        }

        /// The descriptor is closed once the read source let go of it.
        func close() {
            isOpen = false
            source?.cancel()
            source = nil
        }
    }

    private let path: String
    private let peerUserID: (Int32) -> UInt32?
    private let log: @Sendable (String) -> Void
    private let onMessage: @MainActor (ShellToDaemon) -> Void
    private let onConnectionChange: @MainActor (Bool) -> Void
    private let onProbe: @MainActor (Int32?) -> Void

    private var listenSource: MainQueueReadSource?
    private var socketInode: ino_t = 0
    /// Connections that have not said hello yet, oldest first.
    private var pending: [Connection] = []
    private var main: Connection?
    private var didLogRejection = false
    private var readBuffer = [UInt8](repeating: 0, count: 4096)

    /// `true` while the read buffer holds nothing of what was read (for the tests).
    var readBufferIsClear: Bool { !readBuffer.contains { $0 != 0 } }

    /// Listens at `path`; `nil` if that fails, with a line in the log.
    ///
    /// - Parameters:
    ///   - onProbe: A descriptor (non-blocking, close-on-exec) is a new probe connection, and its ownership moves
    ///     to the callee. `nil` means the probe is void because the main connection ended.
    public convenience init?(
        path: String,
        log: @escaping @Sendable (String) -> Void,
        onMessage: @escaping @MainActor (ShellToDaemon) -> Void,
        onConnectionChange: @escaping @MainActor (Bool) -> Void,
        onProbe: @escaping @MainActor (Int32?) -> Void
    ) {
        self.init(
            path: path, peerUserID: UnixDomainSocket.peerUserID, log: log, onMessage: onMessage,
            onConnectionChange: onConnectionChange, onProbe: onProbe
        )
    }

    /// `peerUserID` is replaceable for tests only: a test cannot connect as another user.
    init?(
        path: String,
        peerUserID: @escaping (Int32) -> UInt32?,
        log: @escaping @Sendable (String) -> Void,
        onMessage: @escaping @MainActor (ShellToDaemon) -> Void,
        onConnectionChange: @escaping @MainActor (Bool) -> Void,
        onProbe: @escaping @MainActor (Int32?) -> Void
    ) {
        guard let listening = UnixDomainSocket.listenAtomically(path: path) else {
            log("cannot listen for the GNOME Shell extension")
            return nil
        }
        self.path = path
        self.peerUserID = peerUserID
        self.log = log
        self.onMessage = onMessage
        self.onConnectionChange = onConnectionChange
        self.onProbe = onProbe
        var status = stat()
        if lstat(path, &status) == 0 { socketInode = status.st_ino }
        listenSource = MainQueueReadSource(
            fileDescriptor: listening,
            onReadable: { [weak self] in self?.acceptWaiting(on: listening) },
            onCancelled: { _ = close(listening) }
        )
    }

    /// Sends `message` over the main connection; without one, or for a message of the agent alone, a no-op.
    /// Never blocks. A line above the protocol's limit is dropped, because the extension would end the connection
    /// over it. If the connection has to end here, the callbacks run before this returns.
    public func send(_ message: DaemonToShell) {
        guard let connection = main, let line = ShellWireFormat.encode(message) else { return }
        var bytes = Array(line.utf8)
        guard bytes.count - 1 <= AgentWireFormat.maximumLineBytes else {
            // Without the content, which may be what the user selected.
            log("dropped a message for the GNOME Shell extension that is too long")
            return
        }
        if connection.needsLineBreak { bytes.insert(0x0A, at: 0) }
        let written = AgentConnection.transmit(bytes, on: connection.descriptor)
        let error = errno
        if written == bytes.count {
            connection.needsLineBreak = false
            return
        }
        let isFull = written >= 0 || error == EAGAIN || error == EWOULDBLOCK || error == EINTR
        if isFull, Self.isDroppable(message) {
            if written > 0 { connection.needsLineBreak = true }
            return
        }
        log("the GNOME Shell extension does not take messages; disconnecting it")
        endMain()
    }

    /// Ends every connection and removes the socket file, without further callbacks. Idempotent.
    public func stop() {
        guard listenSource != nil else { return }
        listenSource?.cancel()
        listenSource = nil
        for connection in pending { connection.close() }
        pending = []
        main?.close()
        main = nil
        // Only the file this hub created.
        var status = stat()
        if lstat(path, &status) == 0, status.st_ino == socketInode { unlink(path) }
    }

    // MARK: Internals

    /// Messages whose loss only shows as a rougher trail or a stale label.
    private static func isDroppable(_ message: DaemonToShell) -> Bool {
        switch message {
        case .overlay(.trailPoint), .overlay(.hudUpdate): true
        default: false
        }
    }

    private func acceptWaiting(on listening: Int32) {
        for _ in 0..<Self.maximumAcceptsPerWakeUp {
            guard let descriptor = UnixDomainSocket.accept(listening: listening) else { return }
            guard peerUserID(descriptor) == getuid() else {
                _ = close(descriptor)
                continue
            }
            if pending.count >= Self.maximumPendingConnections {
                pending.removeFirst().close()
            }
            let connection = Connection(descriptor: descriptor)
            connection.source = MainQueueReadSource(
                fileDescriptor: descriptor,
                onReadable: { [weak self, weak connection] in
                    if let connection { self?.readAvailable(connection) }
                },
                onCancelled: { _ = close(descriptor) }
            )
            pending.append(connection)
        }
    }

    private func readAvailable(_ connection: Connection) {
        while connection.isOpen {
            let count = readBuffer.withUnsafeMutableBytes { Glibc.read(connection.descriptor, $0.baseAddress, $0.count) }
            if count > 0 {
                let lines = readBuffer.withUnsafeBytes {
                    connection.splitter.append(UnsafeRawBufferPointer(rebasing: $0.prefix(count)))
                }
                // The selected text passes through here; the fixed buffer must not keep it until the next read.
                for index in 0..<count { readBuffer[index] = 0 }
                for line in lines where connection.isOpen {
                    handle(line, from: connection)
                }
                if connection.splitter.hasDroppedLine { end(connection) }
            } else if count < 0, errno == EINTR {
                continue
            } else if count < 0, errno == EAGAIN || errno == EWOULDBLOCK {
                return
            } else {
                end(connection)
            }
        }
    }

    private func handle(_ line: Substring, from connection: Connection) {
        guard connection === main else {
            greet(connection, with: line)
            return
        }
        switch ShellWireFormat.decodeShellMessage(line) {
        case .hello:
            break
        case .some(let message):
            onMessage(message)
        case nil:
            // The line itself may hold selected text and never goes to the log.
            if !line.isEmpty { log("dropped an unreadable line from the GNOME Shell extension") }
        }
    }

    private func greet(_ connection: Connection, with line: Substring) {
        pending.removeAll { $0 === connection }
        let version = ShellWireFormat.protocolVersion
        switch ShellHandshake.evaluate(ShellWireFormat.decodeShellMessage(line)) {
        case .accept(.main):
            endMain()
            // A callback of the old connection's end may have stopped the hub.
            guard listenSource != nil else {
                connection.close()
                return
            }
            main = connection
            send(.welcome(protocolVersion: version))
            // The welcome may have failed and ended the connection again.
            if main === connection { onConnectionChange(true) }
        case .accept(.probe):
            defer { connection.close() }
            guard main != nil, let welcome = ShellWireFormat.encode(.welcome(protocolVersion: version)),
                  UnixDomainSocket.sendLine(welcome, on: connection.descriptor) else { return }
            // A duplicate is the callee's own; the original goes away with its read source.
            let handedOver = fcntl(connection.descriptor, F_DUPFD_CLOEXEC, 0)
            if handedOver >= 0 { onProbe(handedOver) }
        case .reject(let rejection):
            if let answer = ShellWireFormat.encode(.reject(protocolVersion: version)) {
                _ = UnixDomainSocket.sendLine(answer, on: connection.descriptor)
            }
            connection.close()
            logOnce(rejection)
        case .invalid:
            connection.close()
        }
    }

    private func logOnce(_ rejection: ShellHandshake.Rejection) {
        guard !didLogRejection else { return }
        didLogRejection = true
        switch rejection {
        case .protocolVersion(let version):
            log("rejected the GNOME Shell extension: it speaks protocol \(version), not \(ShellWireFormat.protocolVersion)")
        case .shellVersion(let version):
            let major = ShellHandshake.shellMajor(version).map(String.init) ?? "unknown"
            log("rejected the GNOME Shell extension: GNOME Shell \(major) is not supported")
        }
    }

    private func end(_ connection: Connection) {
        if connection === main {
            endMain()
        } else {
            pending.removeAll { $0 === connection }
            connection.close()
        }
    }

    private func endMain() {
        guard let connection = main else { return }
        main = nil
        connection.close()
        onProbe(nil)
        // Nothing more once `stop()` was called from `onProbe`.
        if listenSource != nil { onConnectionChange(false) }
    }
}
#endif
