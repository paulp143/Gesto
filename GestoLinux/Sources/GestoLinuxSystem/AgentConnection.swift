#if os(Linux)
import Foundation
import Glibc
import GestoAgentProtocol

/// The daemon's end of the connection to the GTK agent (issue #172): starts the agent with one end of a
/// Unix socket pair as its standard input, reads its messages and sends the daemon's. The socket works
/// both ways, so the agent writes its messages to file descriptor 0 as well; its standard output and
/// error stay the daemon's, for logging.
///
/// The daemon never blocks on the agent: the socket is non-blocking and a message that does not fit is
/// dropped. The agent ends when it reads end-of-file, so it cannot outlive the daemon. After an
/// unexpected end the agent is started once more; after a second end in quick succession (it ran less than
/// `healthyRunSeconds`) the daemon goes on without it.
@MainActor
public final class AgentConnection {
    /// `true` while an agent is connected.
    public private(set) var isRunning = false

    /// Called at every end of the agent that nobody asked for, before it is started once more. What the agent
    /// knew goes with it, such as the page it watched (issue #336). Not called for `stop()`.
    public var onEnded: (@MainActor () -> Void)?

    private let executablePath: String
    private let arguments: [String]
    private let enablesHUD: Bool
    private let healthyRunSeconds: Double
    private let log: @Sendable (String) -> Void
    private let onMessage: @MainActor (AgentToDaemon) -> Void

    private var descriptor: Int32 = -1
    private var source: MainQueueReadSource?
    private var process: Process?
    private var splitter = LineSplitter()
    private var readBuffer = [UInt8](repeating: 0, count: 4096)
    /// A write that stopped halfway left a broken line in the socket; the next message starts with a
    /// newline so the agent drops that line instead of gluing it to the next one.
    private var needsLineBreak = false
    private var restartsLeft = 1
    /// `systemUptime` when the running agent was started.
    private var startedAt = 0.0
    private var isStopping = false

    public init(
        executablePath: String,
        arguments: [String] = [],
        enablesHUD: Bool,
        healthyRunSeconds: Double = 60,
        log: @escaping @Sendable (String) -> Void,
        onMessage: @escaping @MainActor (AgentToDaemon) -> Void
    ) {
        self.executablePath = executablePath
        self.arguments = arguments
        self.enablesHUD = enablesHUD
        self.healthyRunSeconds = healthyRunSeconds
        self.log = log
        self.onMessage = onMessage
    }

    /// Starts the agent. `false` if the socket pair or the process could not be created.
    public func start() -> Bool {
        guard !isRunning else { return true }
        isStopping = false

        var pair: [Int32] = [0, 0]
        guard socketpair(AF_UNIX, Int32(SOCK_STREAM.rawValue) | Int32(SOCK_CLOEXEC.rawValue), 0, &pair) == 0 else {
            log("cannot create a socket pair for the agent (errno \(errno))")
            return false
        }
        let daemonEnd = pair[0]
        let agentEnd = pair[1]
        _ = fcntl(daemonEnd, F_SETFL, fcntl(daemonEnd, F_GETFL) | O_NONBLOCK)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        // Software rendering: no GL or Vulkan driver is loaded, which keeps the agent small.
        environment["GSK_RENDERER"] = "cairo"
        // The HUD needs X11 windows; under XWayland this also keeps GTK off the Wayland backend.
        if enablesHUD { environment["GDK_BACKEND"] = "x11" }
        process.environment = environment
        process.standardInput = FileHandle(fileDescriptor: agentEnd, closeOnDealloc: false)
        do {
            try process.run()
        } catch {
            log("cannot start the agent \(executablePath): \(error)")
            _ = close(daemonEnd)
            _ = close(agentEnd)
            return false
        }
        // The child has its own copy; closing ours lets it see end-of-file when the daemon ends.
        _ = close(agentEnd)

        self.process = process
        descriptor = daemonEnd
        splitter = LineSplitter()
        needsLineBreak = false
        isRunning = true
        startedAt = ProcessInfo.processInfo.systemUptime
        source = MainQueueReadSource(
            fileDescriptor: daemonEnd,
            onReadable: { [weak self] in self?.readAvailable() },
            onCancelled: { _ = close(daemonEnd) }
        )
        return true
    }

    /// Sends `message`; a no-op without a connected agent. Never blocks: if the socket is full the
    /// message is dropped. `false` unless the whole message went in.
    @discardableResult
    public func send(_ message: DaemonToAgent) -> Bool {
        guard isRunning, descriptor >= 0 else { return false }
        var bytes = Array(AgentWireFormat.encode(message).utf8)
        if needsLineBreak {
            bytes.insert(0x0A, at: 0)
        }
        let written = Self.transmit(bytes, on: descriptor)
        // With nothing written the broken line is still open.
        if written > 0 {
            needsLineBreak = written < bytes.count
        }
        return written == bytes.count
    }

    /// Ends the connection and the agent. Idempotent; does not wait. The agent would also end by itself
    /// when it reads end-of-file.
    public func stop() {
        isStopping = true
        let agent = process
        disconnect()
        if let agent, agent.isRunning { agent.terminate() }
    }

    // MARK: Internals

    /// One non-blocking write without SIGPIPE: a peer that is gone makes `send` fail with EPIPE instead
    /// of ending the daemon. Returns the bytes written, or a negative value with `errno` set.
    nonisolated static func transmit(_ bytes: [UInt8], on descriptor: Int32) -> Int {
        bytes.withUnsafeBytes { Glibc.send(descriptor, $0.baseAddress, $0.count, Int32(MSG_NOSIGNAL)) }
    }

    private func disconnect() {
        source?.cancel()
        source = nil
        descriptor = -1
        process = nil
        isRunning = false
    }

    private func readAvailable() {
        while descriptor >= 0 {
            let count = readBuffer.withUnsafeMutableBytes { Glibc.read(descriptor, $0.baseAddress, $0.count) }
            if count > 0 {
                let lines = readBuffer.withUnsafeBytes { splitter.append(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
                for line in lines {
                    if let message = AgentWireFormat.decodeAgentMessage(line) {
                        onMessage(message)
                    } else if !line.isEmpty {
                        log("dropped an unreadable line from the agent")
                    }
                }
            } else if count == 0 {
                agentEnded()
                return
            } else if errno == EINTR {
                continue
            } else if errno == EAGAIN || errno == EWOULDBLOCK {
                return
            } else {
                agentEnded()
                return
            }
        }
    }

    private func agentEnded() {
        guard !isStopping else { return }
        // An agent that ran for a while before it ended crashed; one that ends at once cannot start here. Only
        // the second kind may use up the budget, or an agent that crashes twice over weeks would be gone for good.
        if ProcessInfo.processInfo.systemUptime - startedAt >= healthyRunSeconds {
            restartsLeft = 1
        }
        disconnect()
        onEnded?()
        if restartsLeft > 0 {
            restartsLeft -= 1
            log("the agent ended; starting it once more")
            _ = start()
        } else {
            log("the agent stopped twice; continuing without it")
        }
    }
}
#endif
