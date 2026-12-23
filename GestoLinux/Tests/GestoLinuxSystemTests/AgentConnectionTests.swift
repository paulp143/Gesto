#if os(Linux)
import Foundation
import Glibc
import GestoAgentProtocol
import Testing
@testable import GestoLinuxSystem

/// The agent is replaced by small shell scripts that speak the line protocol. Like the real agent they
/// write their messages to file descriptor 0: the socket is their standard input and works both ways,
/// while their standard output stays free for logging (`>&0` below).
@MainActor
@Suite("AgentConnection")
struct AgentConnectionTests {
    @MainActor
    private final class Inbox {
        var messages: [AgentToDaemon] = []
        var logs: [String] = []
    }

    private static func connection(
        _ script: String,
        enablesHUD: Bool = true,
        healthyRunSeconds: Double = 60,
        inbox: Inbox
    ) -> AgentConnection {
        AgentConnection(
            executablePath: "/bin/sh",
            arguments: ["-c", script],
            enablesHUD: enablesHUD,
            healthyRunSeconds: healthyRunSeconds,
            log: { message in Task { @MainActor in inbox.logs.append(message) } },
            onMessage: { inbox.messages.append($0) }
        )
    }

    private static func temporaryFile() -> String {
        FileManager.default.temporaryDirectory.appendingPathComponent("gesto-agent-\(UUID().uuidString)").path
    }

    @Test func receivesReady() async {
        let inbox = Inbox()
        let connection = Self.connection(#"printf 'ready\t1\n' >&0; cat >/dev/null"#, inbox: inbox)
        defer { connection.stop() }
        #expect(connection.start())
        #expect(connection.isRunning)
        #expect(await eventually { inbox.messages == [.ready(hud: true, trail: false)] })
    }

    @Test func unreadableLinesAreDropped() async {
        let inbox = Inbox()
        let connection = Self.connection(#"printf 'garbage\n\nready\t0\nopen-settings\n' >&0; cat >/dev/null"#, inbox: inbox)
        defer { connection.stop() }
        #expect(connection.start())
        #expect(await eventually { inbox.messages == [.ready(hud: false, trail: false), .openSettings] })
    }

    @Test func sentMessagesReachTheAgent() async throws {
        let file = Self.temporaryFile()
        defer { try? FileManager.default.removeItem(atPath: file) }
        let inbox = Inbox()
        let connection = Self.connection("cat > '\(file)'", inbox: inbox)
        defer { connection.stop() }
        #expect(connection.start())
        connection.send(.hudShow)
        connection.send(.hudUpdate(arrows: "↑←", label: "Rückgängig"))
        #expect(await eventually {
            (try? String(contentsOfFile: file, encoding: .utf8)) == "hud-show\nhud-update\t↑←\tRückgängig\n"
        })
    }

    @Test func agentGetsTheRendererAndTheX11BackendWithAHud() async {
        let inbox = Inbox()
        let script = #"[ "$GSK_RENDERER" = cairo ] && [ "$GDK_BACKEND" = x11 ] && printf 'ready\t1\n' >&0 || printf 'ready\t0\n' >&0; cat >/dev/null"#
        let connection = Self.connection(script, enablesHUD: true, inbox: inbox)
        defer { connection.stop() }
        #expect(connection.start())
        #expect(await eventually { inbox.messages == [.ready(hud: true, trail: false)] })
    }

    @Test func agentGetsNoX11BackendWithoutAHud() async {
        let inbox = Inbox()
        // The child inherits the test process's environment; clear it so only the connection can add the backend.
        unsetenv("GDK_BACKEND")
        let script = #"[ -z "$GDK_BACKEND" ] && [ "$GSK_RENDERER" = cairo ] && printf 'ready\t1\n' >&0 || printf 'ready\t0\n' >&0; cat >/dev/null"#
        let connection = Self.connection(script, enablesHUD: false, inbox: inbox)
        defer { connection.stop() }
        #expect(connection.start())
        #expect(await eventually { inbox.messages == [.ready(hud: true, trail: false)] })
    }

    @Test func sendAfterStopIsANoOp() {
        let inbox = Inbox()
        let connection = Self.connection("cat >/dev/null", inbox: inbox)
        #expect(connection.start())
        connection.stop()
        #expect(!connection.isRunning)
        connection.send(.hudShow)
        connection.send(.tray(.paused))
    }

    @Test func sendBeforeStartIsANoOp() {
        let connection = Self.connection("cat >/dev/null", inbox: Inbox())
        connection.send(.hudHide)
        #expect(!connection.isRunning)
    }

    @Test func sendTellsWhetherTheWholeMessageWentIn() {
        let connection = Self.connection("sleep 5", inbox: Inbox())
        defer { connection.stop() }
        #expect(!connection.send(.hudHide), "no agent yet")
        #expect(connection.start())
        #expect(connection.send(.hudHide))
        // The agent reads nothing: the socket fills, and what no longer fits is told as not sent.
        let large = DaemonToAgent.problem(title: "t", body: String(repeating: "a", count: 4096))
        var sawRefusal = false
        for _ in 0..<10_000 where !sawRefusal { sawRefusal = !connection.send(large) }
        #expect(sawRefusal)
        #expect(!connection.send(large))
    }

    /// The agent that ends at once is started once more, and then given up (the daemon goes on without it).
    @Test func eofRestartsOnce() async {
        let inbox = Inbox()
        let connection = Self.connection(#"printf 'ready\t0\n' >&0"#, inbox: inbox)
        defer { connection.stop() }
        #expect(connection.start())
        #expect(await eventually { !connection.isRunning && inbox.messages.count == 2 })
        #expect(inbox.messages == [.ready(hud: false, trail: false), .ready(hud: false, trail: false)])
        #expect(await eventually { inbox.logs.contains { $0.contains("stopped twice") } })
    }

    /// What the agent knew (the page it watched) ends with it: the owner is told at every unexpected end, before the
    /// restart, and not at `stop()`.
    @Test func everyUnexpectedEndIsReportedBeforeTheRestart() async {
        let inbox = Inbox()
        let connection = Self.connection(#"printf 'ready\t0\n' >&0"#, inbox: inbox)
        var ended = 0
        connection.onEnded = { ended += 1 }
        defer { connection.stop() }
        #expect(connection.start())
        #expect(await eventually { !connection.isRunning && inbox.messages.count == 2 })
        #expect(ended == 2)
    }

    @Test func stopIsNotAnUnexpectedEnd() async {
        let inbox = Inbox()
        let connection = Self.connection(#"printf 'ready\t1\n' >&0; cat >/dev/null"#, inbox: inbox)
        var ended = 0
        connection.onEnded = { ended += 1 }
        #expect(connection.start())
        #expect(await eventually { inbox.messages.count == 1 })
        connection.stop()
        _ = await eventually(timeoutMilliseconds: 300) { false }
        #expect(ended == 0)
    }

    /// An agent that ran for a while before it ended is a crash, not a start-up failure: the restart budget
    /// is fresh again, so an agent that crashes twice over weeks does not disappear for good.
    @Test func anAgentThatRanForAWhileGetsFreshRestarts() async {
        let inbox = Inbox()
        let connection = Self.connection(
            #"printf 'ready\t0\n' >&0; sleep 0.4"#, healthyRunSeconds: 0.2, inbox: inbox
        )
        defer { connection.stop() }
        #expect(connection.start())
        #expect(await eventually(timeoutMilliseconds: 5000) { inbox.messages.count >= 4 })
        #expect(connection.isRunning)
        #expect(!inbox.logs.contains { $0.contains("stopped twice") })
    }

    @Test func stopDoesNotRestartTheAgent() async {
        let inbox = Inbox()
        let connection = Self.connection(#"printf 'ready\t1\n' >&0; cat >/dev/null"#, inbox: inbox)
        #expect(connection.start())
        #expect(await eventually { inbox.messages.count == 1 })
        connection.stop()
        _ = await eventually(timeoutMilliseconds: 300) { false }
        #expect(inbox.messages.count == 1)
        #expect(!connection.isRunning)
    }

    @Test func missingAgentProgramFailsToStart() {
        let inbox = Inbox()
        let connection = AgentConnection(
            executablePath: "/nonexistent/gesto-agent",
            enablesHUD: false,
            log: { _ in },
            onMessage: { inbox.messages.append($0) }
        )
        #expect(!connection.start())
        #expect(!connection.isRunning)
    }

    /// A write to a socket whose peer is gone would raise SIGPIPE and end the daemon.
    @Test func transmitSurvivesAClosedPeer() {
        var pair: [Int32] = [0, 0]
        #expect(socketpair(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0, &pair) == 0)
        _ = close(pair[1])
        let result = AgentConnection.transmit(Array("hud-show\n".utf8), on: pair[0])
        #expect(result < 0)
        #expect(errno == EPIPE)
        _ = close(pair[0])
    }

    @Test func transmitDoesNotBlockOnAFullSocket() {
        var pair: [Int32] = [0, 0]
        #expect(socketpair(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0, &pair) == 0)
        let flags = fcntl(pair[0], F_GETFL)
        _ = fcntl(pair[0], F_SETFL, flags | O_NONBLOCK)
        let chunk = [UInt8](repeating: UInt8(ascii: "a"), count: 4096)
        var sawFull = false
        for _ in 0..<10_000 {
            let written = AgentConnection.transmit(chunk, on: pair[0])
            if written < chunk.count {
                sawFull = true
                break
            }
        }
        #expect(sawFull, "the kernel buffer never filled up")
        _ = close(pair[0])
        _ = close(pair[1])
    }
}

@MainActor
@Suite("ProcessLauncher")
struct ProcessLauncherTests {
    @Test func launchesAProgramWithoutWaiting() async {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-launch-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: file) }
        let launcher = ProcessLauncher(log: { _ in })
        launcher.launchDetached("/bin/sh", arguments: ["-c", "echo started > '\(file)'"])
        #expect(await eventually { FileManager.default.fileExists(atPath: file) })
    }

    @Test func logsAMissingProgram() async {
        @MainActor final class Logs { var lines: [String] = [] }
        let logs = Logs()
        let launcher = ProcessLauncher(log: { line in Task { @MainActor in logs.lines.append(line) } })
        launcher.launchDetached("/nonexistent/gesto-settings", arguments: [])
        #expect(await eventually { logs.lines.contains { $0.contains("cannot start") } })
    }
}
#endif
