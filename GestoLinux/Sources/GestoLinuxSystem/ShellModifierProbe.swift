#if os(Linux)
import Foundation
import Glibc
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// Asks the GNOME Shell extension over its probe connection whether the modifiers are held. One question per press,
/// at most 25 ms of waiting. Not `Sendable`: it is created and used on one thread. It does not own the descriptor,
/// which must be non-blocking.
package final class ShellModifierProbe: ModifierProbe {
    static let timeoutMilliseconds: Int = 25

    private let descriptor: Int32
    private let timeout: Int
    private var splitter = LineSplitter()
    /// Ids start at the monotonic clock, so a new reader knows answers that were meant for the old one.
    private var lastID: Int

    /// Tests with an answering thread pass a longer `timeoutMilliseconds`, so that a loaded machine cannot fail them.
    package init(descriptor: Int32, timeoutMilliseconds: Int = ShellModifierProbe.timeoutMilliseconds) {
        self.descriptor = descriptor
        timeout = timeoutMilliseconds
        var time = timespec()
        clock_gettime(CLOCK_MONOTONIC, &time)
        lastID = Int(time.tv_sec) * 1_000_000_000 + Int(time.tv_nsec)
    }

    package func matches(_ wanted: PointerModifiers) -> Bool? {
        lastID += 1
        guard let line = ShellWireFormat.encode(.modifiersQuery(id: lastID, mask: Int(wanted.rawValue))),
              send(line) else { return nil }
        return answer(to: lastID)
    }

    package func close() {}

    private func send(_ line: String) -> Bool {
        let bytes = Array(line.utf8)
        return AgentConnection.transmit(bytes, on: descriptor) == bytes.count
    }

    /// Reads until the answer to `id` arrives. Older answers and other lines are dropped; the other side ending, an
    /// error or the deadline give `nil`.
    private func answer(to id: Int) -> Bool? {
        let deadline = MonotonicClock.nowMicroseconds() + timeout * 1000
        var buffer = [UInt8](repeating: 0, count: 256)
        while true {
            // The deadline holds for every pass, also one that only read other lines: a peer that keeps sending must not
            // hold the key press up.
            let remaining = (deadline - MonotonicClock.nowMicroseconds() + 999) / 1000
            guard remaining > 0 else { return nil }
            let count = buffer.withUnsafeMutableBytes { Glibc.read(descriptor, $0.baseAddress, $0.count) }
            if count > 0 {
                let lines = buffer.withUnsafeBytes {
                    splitter.append(UnsafeRawBufferPointer(rebasing: $0.prefix(count)))
                }
                for line in lines {
                    if case .modifiersMatch(let answered, let matches) = ShellWireFormat.decodeShellMessage(line),
                       answered == id {
                        return matches
                    }
                }
                continue
            }
            if count == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) { return nil }
            var waiting = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            if poll(&waiting, 1, Int32(remaining)) < 0, errno != EINTR { return nil }
        }
    }
}
#endif
