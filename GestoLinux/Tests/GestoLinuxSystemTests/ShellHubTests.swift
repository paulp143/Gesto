#if os(Linux)
import Foundation
import Glibc
import GestoAgentProtocol
import Testing
@testable import GestoLinuxSystem

/// What the hub told its owner, in order.
@MainActor
private final class Recorder {
    enum Event: Equatable {
        case connected(Bool)
        case message(ShellToDaemon)
        case probe(Bool)
    }

    var events: [Event] = [] {
        didSet {
            if let last = events.last { onEvent?(last) }
        }
    }
    /// Called inside the hub's callback, so a test can act on the hub from there.
    var onEvent: (@MainActor (Event) -> Void)?
    var probes: [Int32] = []
    var logs = LogLines()

    var isConnected: Bool {
        for event in events.reversed() {
            if case .connected(let connected) = event { return connected }
        }
        return false
    }
}

/// `@unchecked`: the hub's log closure is `@Sendable`, and the lock guards the only state.
final class LogLines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func append(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        lines.append(line)
    }

    var all: [String] {
        lock.lock()
        defer { lock.unlock() }
        return lines
    }
}

private typealias Client = ShellClient

/// The extension's end of one connection.
@MainActor
final class ShellClient {
    let descriptor: Int32
    private var splitter = LineSplitter()
    private(set) var lines: [String] = []
    private(set) var isClosedByHub = false
    private var isOpen = true

    init(path: String) throws {
        descriptor = try #require(UnixDomainSocket.connect(path: path))
    }

    func send(_ text: String) {
        _ = UnixDomainSocket.sendLine(text, on: descriptor)
    }

    func hello(_ role: ShellRole, protocolVersion: Int = 1, shellVersion: String = "46.0") {
        send(ShellWireFormat.encode(ShellToDaemon.hello(
            protocolVersion: protocolVersion, role: role, extensionVersion: "1.4.0", shellVersion: shellVersion
        )))
    }

    func poll() {
        guard isOpen else { return }
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            if count > 0 {
                lines += buffer.withUnsafeBytes { splitter.append(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }.map(String.init)
            } else {
                if count == 0 { isClosedByHub = true }
                return
            }
        }
    }

    func receives(_ line: String) async -> Bool {
        await eventually { poll(); return lines.contains(line) }
    }

    func isDisconnected() async -> Bool {
        await eventually { poll(); return isClosedByHub }
    }

    func disconnect() {
        guard isOpen else { return }
        isOpen = false
        _ = close(descriptor)
    }
}

@MainActor
private struct Setup {
    let directory: String
    let path: String
    let recorder = Recorder()
    let hub: ShellHub

    init(peerUserID: @escaping (Int32) -> UInt32? = UnixDomainSocket.peerUserID) throws {
        var template = Array("/tmp/gesto-shell-XXXXXX".utf8CString)
        directory = String(cString: try #require(mkdtemp(&template)))
        path = directory + "/shell.sock"
        let recorder = recorder
        let logs = recorder.logs
        // Created outside `#require`: the macro would take the closures for `@Sendable` ones.
        let created = ShellHub(
            path: path,
            peerUserID: peerUserID,
            log: { logs.append($0) },
            onMessage: { recorder.events.append(.message($0)) },
            onConnectionChange: { recorder.events.append(.connected($0)) },
            onProbe: { descriptor in
                recorder.events.append(.probe(descriptor != nil))
                if let descriptor { recorder.probes.append(descriptor) }
            }
        )
        hub = try #require(created)
    }

    func tearDown() {
        hub.stop()
        for probe in recorder.probes { _ = close(probe) }
        try? FileManager.default.removeItem(atPath: directory)
    }

    func connectMain() async throws -> Client {
        let client = try Client(path: path)
        client.hello(.main)
        #expect(await client.receives("shell-welcome\t1"))
        #expect(await eventually { recorder.isConnected })
        return client
    }
}

@Suite("ShellHub")
@MainActor
struct ShellHubTests {
    @Test func aValidExtensionIsWelcomedAndItsMessagesArrive() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connectMain()
        defer { client.disconnect() }
        client.send("focus-none\nnot a message\ntrigger-down\n")
        #expect(await eventually { setup.recorder.events.count == 3 })
        #expect(setup.recorder.events == [.connected(true), .message(.focusNone), .message(.triggerDown)])
    }

    /// The selected text arrives through the read buffer; it must not stay there until the next read overwrites it.
    @Test func theReadBufferKeepsNothingOfWhatWasRead() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connectMain()
        defer { client.disconnect() }
        let text = PrivateText("selected text that must not stay")
        client.send(ShellWireFormat.encode(ShellToDaemon.selection(id: 1, text: text)))
        #expect(await eventually { setup.recorder.events.count == 2 })
        #expect(setup.recorder.events.last == .message(.selection(id: 1, text: text)))
        #expect(setup.hub.readBufferIsClear)
        // Also after a read that held no complete line.
        client.send("selection\t2\tpart of a line")
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(setup.hub.readBufferIsClear)
    }

    @Test func messagesBehindTheHelloAreNotLost() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try Client(path: setup.path)
        defer { client.disconnect() }
        client.send("shell-hello\t1\tmain\t1.4.0\t46.0\nfocus-none\n")
        #expect(await eventually { setup.recorder.events == [.connected(true), .message(.focusNone)] })
    }

    @Test(arguments: [(2, "46.0"), (1, "45.0"), (1, "47.1"), (1, "unknown")])
    func anUnsupportedExtensionIsRejected(protocolVersion: Int, shellVersion: String) async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        for _ in 0..<2 {
            let client = try Client(path: setup.path)
            defer { client.disconnect() }
            client.hello(.main, protocolVersion: protocolVersion, shellVersion: shellVersion)
            #expect(await client.receives("shell-reject\t1"))
            #expect(await client.isDisconnected())
        }
        #expect(setup.recorder.events.isEmpty)
        #expect(setup.recorder.logs.all.count == 1)
    }

    @Test func aFirstLineThatIsNoHelloDisconnects() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try Client(path: setup.path)
        defer { client.disconnect() }
        client.send("focus-none\n")
        #expect(await client.isDisconnected())
        #expect(client.lines.isEmpty)
        #expect(setup.recorder.events.isEmpty)
    }

    @Test func aPeerOfAnotherUserIsDisconnected() async throws {
        let setup = try Setup(peerUserID: { _ in getuid() + 1 })
        defer { setup.tearDown() }
        let client = try Client(path: setup.path)
        defer { client.disconnect() }
        client.hello(.main)
        #expect(await client.isDisconnected())
        #expect(client.lines.isEmpty)
        #expect(setup.recorder.events.isEmpty)
    }

    @Test func aNewMainConnectionReplacesTheOldOne() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let first = try await setup.connectMain()
        defer { first.disconnect() }
        let second = try Client(path: setup.path)
        defer { second.disconnect() }
        second.hello(.main)
        #expect(await second.receives("shell-welcome\t1"))
        #expect(await first.isDisconnected())
        #expect(setup.recorder.events == [.connected(true), .probe(false), .connected(false), .connected(true)])
        setup.hub.send(.triggerReplay)
        #expect(await second.receives("trigger-replay"))
    }

    @Test func anInvalidNewcomerDoesNotReplaceTheMainConnection() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let first = try await setup.connectMain()
        defer { first.disconnect() }
        let other = try Client(path: setup.path)
        defer { other.disconnect() }
        other.hello(.main, shellVersion: "45.0")
        #expect(await other.isDisconnected())
        setup.hub.send(.triggerReplay)
        #expect(await first.receives("trigger-replay"))
        #expect(setup.recorder.events == [.connected(true)])
    }

    @Test func theEndIsReportedAfterTheLastMessages() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connectMain()
        client.send("trigger-down\ntrigger-up\n")
        client.disconnect()
        #expect(await eventually { !setup.recorder.isConnected })
        #expect(setup.recorder.events == [
            .connected(true), .message(.triggerDown), .message(.triggerUp), .probe(false), .connected(false),
        ])
    }

    @Test func aLineAboveTheLimitDisconnects() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connectMain()
        defer { client.disconnect() }
        client.send(String(repeating: "a", count: AgentWireFormat.maximumLineBytes + 1))
        #expect(await eventually { !setup.recorder.isConnected })
        #expect(await client.isDisconnected())
    }

    @Test func theProbeConnectionIsHandedOver() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connectMain()
        defer { client.disconnect() }
        let probe = try Client(path: setup.path)
        defer { probe.disconnect() }
        probe.hello(.probe)
        #expect(await probe.receives("shell-welcome\t1"))
        #expect(await eventually { setup.recorder.probes.count == 1 })
        // The handed over descriptor belongs to the callee and stays usable.
        let descriptor = try #require(setup.recorder.probes.first)
        #expect(UnixDomainSocket.sendLine("modifiers-query\t1\t0\n", on: descriptor))
        #expect(await probe.receives("modifiers-query\t1\t0"))
        client.disconnect()
        #expect(await eventually { !setup.recorder.isConnected })
        #expect(setup.recorder.events.suffix(2) == [.probe(false), .connected(false)])
        #expect(!probe.isClosedByHub)
    }

    @Test func aProbeWithoutAMainConnectionIsRefused() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let probe = try Client(path: setup.path)
        defer { probe.disconnect() }
        probe.hello(.probe)
        #expect(await probe.isDisconnected())
        #expect(setup.recorder.events.isEmpty)
    }

    @Test func onlyTwoConnectionsWaitForTheirHello() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let clients = try (0..<3).map { _ in try Client(path: setup.path) }
        defer { clients.forEach { $0.disconnect() } }
        #expect(await clients[0].isDisconnected())
        for client in clients.dropFirst() {
            client.poll()
            #expect(!client.isClosedByHub)
        }
        clients[2].hello(.main)
        #expect(await clients[2].receives("shell-welcome\t1"))
    }

    @Test func aFullBufferDropsTrailPointsButAnythingElseDisconnects() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        // This client reads nothing after the welcome.
        let client = try await setup.connectMain()
        defer { client.disconnect() }
        for _ in 0..<100_000 { setup.hub.send(.overlay(.trailPoint)) }
        for _ in 0..<1_000 { setup.hub.send(.overlay(.hudUpdate(arrows: "←", label: "Back"))) }
        #expect(setup.recorder.isConnected)
        setup.hub.send(.overlay(.hudText(String(repeating: "a", count: 8_000), milliseconds: 1000)))
        #expect(!setup.recorder.isConnected)
        #expect(await client.isDisconnected())
    }

    @Test func aMessageAboveTheLineLimitIsDroppedAndTheConnectionStays() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connectMain()
        defer { client.disconnect() }
        setup.hub.send(.openURI(PrivateText("https://example.org/" + String(repeating: "a", count: 20_000))))
        setup.hub.send(.triggerReplay)
        #expect(await client.receives("trigger-replay"))
        #expect(client.lines == ["shell-welcome\t1", "trigger-replay"])
        #expect(setup.recorder.isConnected)
        #expect(setup.recorder.logs.all.count == 1)
        #expect(setup.recorder.logs.all.allSatisfy { !$0.contains("example.org") })
    }

    @Test func anAnswerFromWithinTheMessageHandlerArrives() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let hub = setup.hub
        setup.recorder.onEvent = { event in
            if event == .message(.triggerDown) { hub.send(.triggerReplay) }
        }
        let client = try await setup.connectMain()
        defer { client.disconnect() }
        client.send("trigger-down\n")
        #expect(await client.receives("trigger-replay"))
    }

    /// The owner may give the hub up from any of its callbacks.
    @Test(arguments: [true, false])
    func stoppingFromAConnectionChangeEndsEverything(whenConnected: Bool) async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let hub = setup.hub
        var first: Client?
        if !whenConnected { first = try await setup.connectMain() }
        defer { first?.disconnect() }
        setup.recorder.onEvent = { event in
            if event == .connected(whenConnected) { hub.stop() }
        }
        let client = try Client(path: setup.path)
        defer { client.disconnect() }
        client.send("shell-hello\t1\tmain\t1.4.0\t46.0\nfocus-none\n")
        // As a newcomer that replaces the first connection, it must not stay open in a stopped hub.
        #expect(await client.isDisconnected())
        #expect(!setup.recorder.events.contains(.message(.focusNone)))
        #expect(setup.recorder.events.last == .connected(whenConnected))
        #expect(!FileManager.default.fileExists(atPath: setup.path))
    }

    @Test func manyWaitingConnectionsAreAllAccepted() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        // The backlog holds 4, so they are connected while the hub is free to accept.
        var clients: [Client] = []
        defer { clients.forEach { $0.disconnect() } }
        for index in 0..<12 {
            clients.append(try Client(path: setup.path))
            // Only two may wait: the client before the previous one is dropped once this one was accepted.
            if index >= 2 { #expect(await clients[index - 2].isDisconnected()) }
        }
        clients[11].hello(.main)
        #expect(await clients[11].receives("shell-welcome\t1"))
    }

    @Test func messagesForTheAgentAreNotSent() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connectMain()
        defer { client.disconnect() }
        setup.hub.send(.overlay(.tray(.running)))
        setup.hub.send(.triggerReplay)
        #expect(await client.receives("trigger-replay"))
        #expect(client.lines == ["shell-welcome\t1", "trigger-replay"])
    }

    @Test func theSocketIsOwnerOnlyAndGoesWithTheHub() throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        var status = stat()
        #expect(lstat(setup.path, &status) == 0)
        #expect(status.st_mode & 0o777 == 0o600)
        #expect(!FileManager.default.fileExists(atPath: setup.path + ".new"))
        setup.hub.stop()
        #expect(!FileManager.default.fileExists(atPath: setup.path))
    }

    @Test func aForeignFileAtThePathStaysAndThereIsNoHub() throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let path = setup.directory + "/occupied"
        try Data("precious".utf8).write(to: URL(fileURLWithPath: path))
        let refused = ShellHub(path: path, log: { _ in }, onMessage: { _ in }, onConnectionChange: { _ in }, onProbe: { _ in })
        #expect(refused == nil)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "precious")
    }
}
#endif
