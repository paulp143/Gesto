#if os(Linux)
import CGestoGtk
import Foundation
import Glibc
import GestoAgentProtocol
import GestoLinuxKit
import GestoLinuxSystem

/// The update hub of the agent (issue #207): serves the status of the update helper to the settings window over a
/// private Unix socket, starts `gesto-update` only when there is work, and stops it when the setting goes off.
/// The rules live in `UpdateHubLogic`; this class only carries out its actions with sockets, a child process and
/// GLib file descriptor watches. No Swift concurrency, like the rest of the agent: everything runs on the GTK
/// main thread, and callbacks arrive from GLib through C function pointers.
final class AgentUpdateHub {
    private static let maximumClients = 4

    /// What a GLib callback needs to find its way back; retained once per watch and released by GLib.
    private final class Watch {
        enum Kind { case listener, client(Int32), helper(pid: Int32) }
        unowned let hub: AgentUpdateHub
        let kind: Kind

        init(hub: AgentUpdateHub, kind: Kind) {
            self.hub = hub
            self.kind = kind
        }
    }

    private struct Client {
        var splitter = LineSplitter()
        var source: UInt32
    }

    private struct Helper {
        let descriptor: Int32
        let pid: Int32
        var source: UInt32
        var splitter = LineSplitter()
        var sentAnyStatus = false
    }

    private let helperPath: String
    private let socketPath: String?
    private let setTray: (String?) -> Void
    private let requestQuit: () -> Void
    private var logic = UpdateHubLogic()
    private var listener: Int32 = -1
    private var listenerSource: UInt32 = 0
    private var clients: [Int32: Client] = [:]
    private var helper: Helper?
    private var readBuffer = [UInt8](repeating: 0, count: 4096)

    /// `socketPath` is `nil` without `$XDG_RUNTIME_DIR`: then there is no socket and the rest keeps working.
    init(helperPath: String, socketPath: String?, setTray: @escaping (String?) -> Void, requestQuit: @escaping () -> Void) {
        self.helperPath = helperPath
        self.socketPath = socketPath
        self.setTray = setTray
        self.requestQuit = requestQuit
    }

    /// Opens the socket. No helper starts yet: that waits for the setting.
    func start() {
        guard let socketPath else {
            Self.say("gesto-agent: no XDG_RUNTIME_DIR; the settings window cannot show update status")
            return
        }
        guard let descriptor = UnixDomainSocket.listen(path: socketPath) else {
            Self.say("gesto-agent: cannot open the update socket; the settings window cannot show update status")
            return
        }
        listener = descriptor
        listenerSource = watch(descriptor, kind: .listener)
    }

    /// The "check for updates" setting, passed on by the daemon.
    func settingChanged(isEnabled: Bool) {
        apply(logic.settingChanged(isEnabled: isEnabled))
    }

    /// The agent ends: the helper is stopped and the socket file removed. A stale file would be replaced at the
    /// next start anyway.
    func stop() {
        closeHelper()
        if listener >= 0 {
            gesto_source_remove(listenerSource)
            close(listener)
            listener = -1
            if let socketPath { unlink(socketPath) }
        }
        for descriptor in Array(clients.keys) { closeClient(descriptor) }
    }

    // MARK: Carrying out the logic's actions

    private func apply(_ actions: [UpdateHubAction]) {
        for action in actions {
            switch action {
            case .spawnHelper(let initial):
                spawnHelper(initial: initial)
            case .sendToHelper(let command):
                if let helper, !UnixDomainSocket.sendLine(UpdateWireFormat.encode(command), on: helper.descriptor) {
                    // The helper ended meanwhile and the command was not written: it goes to a new helper.
                    closeHelper(terminate: false)
                    apply(logic.helperRejected(command))
                }
            case .stopHelper:
                closeHelper()
            case .broadcast(let status):
                broadcast(status)
            case .setTrayLabel(let label):
                setTray(label)
            case .quitGesto:
                requestQuit()
            }
        }
    }

    private func broadcast(_ status: UpdateStatusMessage) {
        let line = UpdateWireFormat.encode(.status(status))
        for (descriptor, _) in clients where !UnixDomainSocket.sendLine(line, on: descriptor) {
            // A window that cannot take a short line is stuck or gone; it reconnects and gets the status again.
            closeClient(descriptor)
        }
    }

    // MARK: The helper

    private func spawnHelper(initial: [UpdateCommand]) {
        var pair: [Int32] = [0, 0]
        guard socketpair(AF_UNIX, Int32(SOCK_STREAM.rawValue) | Int32(SOCK_CLOEXEC.rawValue), 0, &pair) == 0 else {
            Self.say("gesto-agent: cannot create a socket pair for gesto-update (errno \(errno))")
            apply(logic.helperSpawnFailed())
            return
        }
        let ownEnd = pair[0]
        let helperEnd = pair[1]
        _ = fcntl(ownEnd, F_SETFL, fcntl(ownEnd, F_GETFL) | O_NONBLOCK)

        let path = strdup(helperPath)
        defer { free(path) }
        let argv: [UnsafePointer<CChar>?] = [path.map { UnsafePointer($0) }, nil]
        // The exit callback needs the process id to tell the current helper from one that was stopped earlier. The
        // id is known only after the spawn returns; GLib delivers the exit on this same main thread, so it is set
        // before any callback can read it.
        let exitContext = ExitContext(hub: self)
        let exitContextPointer = Unmanaged.passRetained(exitContext).toOpaque()
        let pid = gesto_spawn_with_stdin(
            argv,
            helperEnd,
            { context, code in
                guard let context else { return }
                let exitContext = Unmanaged<ExitContext>.fromOpaque(context).takeUnretainedValue()
                exitContext.hub.helperEnded(code: code, pid: exitContext.pid)
            },
            exitContextPointer,
            { context in
                if let context { Unmanaged<ExitContext>.fromOpaque(context).release() }
            }
        )
        exitContext.pid = pid
        // The child has its own copy; closing ours lets it see end-of-file when the agent ends.
        close(helperEnd)
        guard pid > 0 else {
            close(ownEnd)
            Self.say("gesto-agent: cannot start \(helperPath)")
            apply(logic.helperSpawnFailed())
            return
        }
        helper = Helper(descriptor: ownEnd, pid: pid, source: watch(ownEnd, kind: .helper(pid: pid)))
        for command in initial {
            _ = UnixDomainSocket.sendLine(UpdateWireFormat.encode(command), on: ownEnd)
        }
    }

    /// What the exit callback of GLib needs: the hub and the process id of the helper it belongs to.
    private final class ExitContext {
        unowned let hub: AgentUpdateHub
        var pid: Int32 = 0
        init(hub: AgentUpdateHub) { self.hub = hub }
    }

    /// The exit callback of GLib: the helper that is running ended by itself. A helper that was stopped earlier, or
    /// replaced by a newer one, reports its exit late; it must not touch the newer helper.
    private func helperEnded(code: Int32, pid: Int32) {
        guard let current = helper, current.pid == pid else { return }
        let sentAnyStatus = current.sentAnyStatus
        // Read what the helper wrote last (its final status) before the socket goes.
        readHelper()
        let finalSentAnyStatus = helper?.sentAnyStatus ?? sentAnyStatus
        closeHelper(terminate: false)
        apply(logic.helperExited(status: code, sentAnyStatus: finalSentAnyStatus))
    }

    private func closeHelper(terminate: Bool = true) {
        guard let current = helper else { return }
        helper = nil
        gesto_source_remove(current.source)
        close(current.descriptor)
        if terminate { kill(current.pid, SIGTERM) }
    }

    private func readHelper() {
        guard helper != nil else { return }
        let (lines, ended) = drain(helper!.descriptor, splitter: &helper!.splitter)
        for line in lines {
            guard let event = UpdateWireFormat.decodeEvent(line) else { continue }
            if case .status = event { helper?.sentAnyStatus = true }
            apply(logic.helperSent(event))
        }
        // End-of-file without an exit callback yet: the exit callback follows and does the cleanup.
        _ = ended
    }

    // MARK: Clients (settings windows)

    private func acceptClients() {
        while let descriptor = UnixDomainSocket.accept(listening: listener) {
            guard UnixDomainSocket.peerUserID(descriptor) == getuid(), clients.count < Self.maximumClients else {
                close(descriptor)
                continue
            }
            clients[descriptor] = Client(source: watch(descriptor, kind: .client(descriptor)))
            // A window that just connected shows the current state at once.
            if !UnixDomainSocket.sendLine(UpdateWireFormat.encode(.status(logic.status)), on: descriptor) {
                closeClient(descriptor)
            }
        }
    }

    private func readClient(_ descriptor: Int32) {
        guard clients[descriptor] != nil else { return }
        let (lines, ended) = drain(descriptor, splitter: &clients[descriptor]!.splitter)
        for line in lines {
            if let command = UpdateWireFormat.decodeCommand(line) { apply(logic.clientSent(command)) }
        }
        if ended { closeClient(descriptor) }
    }

    private func closeClient(_ descriptor: Int32, sourceIsGone: Bool = false) {
        guard let client = clients.removeValue(forKey: descriptor) else { return }
        if !sourceIsGone { gesto_source_remove(client.source) }
        close(descriptor)
    }

    // MARK: GLib plumbing

    /// Reads all that is there. `ended` is true at end-of-file or a hard error.
    private func drain(_ descriptor: Int32, splitter: inout LineSplitter) -> (lines: [Substring], ended: Bool) {
        var lines: [Substring] = []
        while true {
            let count = readBuffer.withUnsafeMutableBytes { Glibc.read(descriptor, $0.baseAddress, $0.count) }
            if count > 0 {
                lines += readBuffer.withUnsafeBytes { splitter.append(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
            } else if count == 0 {
                return (lines, true)
            } else if errno == EINTR {
                continue
            } else {
                return (lines, errno != EAGAIN && errno != EWOULDBLOCK)
            }
        }
    }

    private func watch(_ descriptor: Int32, kind: Watch.Kind) -> UInt32 {
        let context = Unmanaged.passRetained(Watch(hub: self, kind: kind)).toOpaque()
        return gesto_watch_fd(
            descriptor,
            { context, value in
                guard let context else { return }
                let watch = Unmanaged<Watch>.fromOpaque(context).takeUnretainedValue()
                watch.hub.ready(watch.kind, isReadable: value == 1)
            },
            context,
            { context in
                if let context { Unmanaged<Watch>.fromOpaque(context).release() }
            }
        )
    }

    private func ready(_ kind: Watch.Kind, isReadable: Bool) {
        switch kind {
        case .listener:
            if isReadable { acceptClients() }
        case .client(let descriptor):
            if isReadable {
                readClient(descriptor)
            } else {
                // Hangup or error: GLib already removed this source.
                closeClient(descriptor, sourceIsGone: true)
            }
        case .helper(let pid):
            guard helper?.pid == pid else { return }
            if isReadable {
                readHelper()
            } else {
                readHelper()
                // GLib removed the source; the exit callback closes the descriptor. Keep the entry until then.
                helper?.source = 0
            }
        }
    }

    private static func say(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}
#endif
