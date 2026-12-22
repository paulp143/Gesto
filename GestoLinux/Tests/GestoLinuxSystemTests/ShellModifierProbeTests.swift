#if os(Linux)
import Foundation
import Glibc
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit
import Testing
@testable import GestoLinuxSystem

/// A connected pair; `near` is the probe's end and non-blocking, `far` the extension's.
private struct Pair {
    let near: Int32
    let far: Int32

    init() throws {
        var ends: [Int32] = [0, 0]
        try #require(socketpair(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0, &ends) == 0)
        near = ends[0]
        far = ends[1]
        _ = fcntl(near, F_SETFL, fcntl(near, F_GETFL) | O_NONBLOCK)
    }

    /// Ends the connection, which also wakes a thread that still reads at the other end.
    func close() {
        _ = shutdown(far, Int32(SHUT_RDWR))
        _ = Glibc.close(near)
        _ = Glibc.close(far)
    }
}

/// Answers every question that arrives on `descriptor` with the lines `reply` gives for its id, until the other side
/// closes. The thread reads from a duplicate of its own: a descriptor number that the test closed could name the
/// socket of the next test.
private func answer(on original: Int32, with reply: @escaping @Sendable (Int) -> [String]) {
    let descriptor = dup(original)
    Thread {
        defer { _ = close(descriptor) }
        var splitter = LineSplitter()
        var buffer = [UInt8](repeating: 0, count: 256)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            guard count > 0 else { return }
            let lines = buffer.withUnsafeBytes { splitter.append(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
            for line in lines {
                guard case .modifiersQuery(let id, _) = ShellWireFormat.decodeDaemonMessage(line) else { continue }
                for text in reply(id) { _ = UnixDomainSocket.sendLine(text, on: descriptor) }
            }
        }
    }.start()
}

private func match(_ id: Int, _ matches: Bool) -> String {
    ShellWireFormat.encode(ShellToDaemon.modifiersMatch(id: id, matches: matches))
}

@Suite("Shell modifier probe", .serialized)
struct ShellModifierProbeTests {
    private static let patient = 2000

    @Test(arguments: [true, false])
    func theAnswerOfTheExtensionIsReturned(expected: Bool) throws {
        let pair = try Pair()
        defer { pair.close() }
        answer(on: pair.far) { [match($0, expected)] }
        let probe = ShellModifierProbe(descriptor: pair.near, timeoutMilliseconds: Self.patient)
        #expect(probe.matches([.option]) == expected)
        #expect(probe.matches([.option]) == expected)
    }

    @Test func anOlderAnswerAndOtherLinesAreDropped() throws {
        let pair = try Pair()
        defer { pair.close() }
        answer(on: pair.far) { [match($0 - 1, true), "focus-none\n", "nonsense\n", match($0, false)] }
        let probe = ShellModifierProbe(descriptor: pair.near, timeoutMilliseconds: Self.patient)
        #expect(probe.matches([.option]) == false)
    }

    @Test func silenceIsUnknownAfterTheDeadline() throws {
        let pair = try Pair()
        defer { pair.close() }
        let started = MonotonicClock.nowMicroseconds()
        #expect(ShellModifierProbe(descriptor: pair.near).matches([.option]) == nil)
        let waited = MonotonicClock.nowMicroseconds() - started
        #expect(waited >= ShellModifierProbe.timeoutMilliseconds * 1000)
        // Generous: other suites run at the same time.
        #expect(waited < 1_000_000)
    }

    @Test func aPeerThatIsGoneIsUnknownAtOnce() throws {
        let pair = try Pair()
        defer { _ = close(pair.near) }
        _ = close(pair.far)
        #expect(ShellModifierProbe(descriptor: pair.near).matches([.option]) == nil)
    }

    @Test func theIdsRiseAndStartAtTheClock() throws {
        let pair = try Pair()
        defer { pair.close() }
        let before = MonotonicClock.nowMicroseconds() * 1000
        let probe = ShellModifierProbe(descriptor: pair.near)
        _ = probe.matches([.option])
        _ = probe.matches([.option, .shift])
        var buffer = [UInt8](repeating: 0, count: 256)
        let count = read(pair.far, &buffer, buffer.count)
        let lines = String(decoding: buffer[0..<max(count, 0)], as: UTF8.self).split(separator: "\n")
        let ids = lines.compactMap { line -> Int? in
            if case .modifiersQuery(let id, _) = ShellWireFormat.decodeDaemonMessage(line) { id } else { nil }
        }
        #expect(ids.count == 2)
        #expect(ids.first.map { $0 > before } == true)
        #expect(ids == ids.sorted() && Set(ids).count == 2)
        #expect(lines.last?.hasSuffix("\t5") == true)
    }

    // MARK: The reader's slot

    private func modified() throws -> GestureTrigger {
        try #require(GestureTrigger(button: .primary, modifiers: [.option]))
    }

    /// Alt and click keeps working after the trigger went to the right button and back, and after a new connection.
    @Test func theSlotAsksOnlyForATriggerWithModifiersAndKeepsTheConnection() throws {
        let pair = try Pair()
        defer { _ = close(pair.far) }
        answer(on: pair.far) { [match($0, true)] }
        var slot = ModifierProbeSlot(kind: .shell, shellDescriptor: pair.near, shellTimeout: Self.patient)
        defer { slot.close() }
        #expect(slot.probe == nil)
        slot.follow(.secondaryButtonDrag)
        #expect(slot.probe == nil)
        slot.follow(try modified())
        #expect(slot.probe?.matches([.option]) == true)
        slot.follow(.secondaryButtonDrag)
        #expect(slot.probe == nil)
        slot.follow(try modified())
        #expect(slot.probe?.matches([.option]) == true)
    }

    @Test func aConnectionThatArrivesLaterIsUsedAtOnce() throws {
        let pair = try Pair()
        defer { _ = close(pair.far) }
        answer(on: pair.far) { [match($0, true)] }
        var slot = ModifierProbeSlot(kind: .shell, shellDescriptor: nil, shellTimeout: Self.patient)
        defer { slot.close() }
        slot.follow(try modified())
        #expect(slot.probe == nil)
        slot.replaceShellDescriptor(pair.near)
        #expect(slot.probe?.matches([.option]) == true)
        slot.replaceShellDescriptor(nil)
        #expect(slot.probe == nil)
        // The slot closed the replaced descriptor.
        #expect(fcntl(pair.near, F_GETFD) == -1)
    }

    /// XWayland sets `DISPLAY`; the shell's question must still never go to an X server.
    @Test(arguments: [ModifierProbeKind.shell, .none])
    func onlyAnX11SessionConnectsToAnXServer(kind: ModifierProbeKind) throws {
        var connections = 0
        var slot = ModifierProbeSlot(kind: kind, shellDescriptor: nil) {
            connections += 1
            return nil
        }
        slot.follow(try modified())
        #expect(connections == 0)
        var x11 = ModifierProbeSlot(kind: .x11, shellDescriptor: nil) {
            connections += 1
            return nil
        }
        x11.follow(try modified())
        #expect(connections == 1)
    }

    @Test func theSessionDecidesWhereToAsk() async {
        await MainActor.run {
            #expect(DaemonApp.modifierProbeKind(for: .x11) == .x11)
            #expect(DaemonApp.modifierProbeKind(for: .unknown) == .x11)
            #expect(DaemonApp.modifierProbeKind(for: .gnomeWayland) == .shell)
            #expect(DaemonApp.modifierProbeKind(for: .wayland) == .none)
        }
    }
}
#endif
