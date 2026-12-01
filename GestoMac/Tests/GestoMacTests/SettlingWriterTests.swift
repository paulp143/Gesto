import Testing

@MainActor
@Suite("Settling writer (issue #177 launch review)")
struct SettlingWriterTests {
    private final class Log {
        var written: [Int] = []
    }

    private func makeWriter() -> (SettlingWriter<Int>, ManualOneShotTimer, Log) {
        let timer = ManualOneShotTimer()
        return (SettlingWriter<Int>(delay: .milliseconds(300), timer: timer), timer, Log())
    }

    @Test func aProposalIsWrittenOnlyWhenItSettles() {
        let (writer, timer, log) = makeWriter()
        writer.propose(1) { log.written.append($0) }
        #expect(log.written.isEmpty)
        #expect(writer.pending == 1)
        #expect(timer.pendingDelay == .milliseconds(300))
        timer.fire()
        #expect(log.written == [1])
        #expect(writer.pending == nil)
    }

    @Test func aNewerProposalReplacesTheOlderOne() {
        let (writer, timer, log) = makeWriter()
        writer.propose(1) { log.written.append($0) }
        writer.propose(2) { log.written.append($0) }
        writer.propose(3) { log.written.append($0) }
        timer.fire()
        #expect(log.written == [3])
    }

    @Test func flushWritesAtOnceAndNothingFollows() {
        let (writer, timer, log) = makeWriter()
        writer.propose(4) { log.written.append($0) }
        writer.flush()
        #expect(log.written == [4])
        #expect(writer.pending == nil)
        timer.fire()
        #expect(log.written == [4])
    }

    @Test func flushWithoutAProposalWritesNothing() {
        let (writer, _, log) = makeWriter()
        writer.flush()
        #expect(log.written.isEmpty)
    }

    @Test func cancelDropsThePendingValue() {
        let (writer, timer, log) = makeWriter()
        writer.propose(5) { log.written.append($0) }
        writer.cancel()
        #expect(writer.pending == nil)
        timer.fire()
        writer.flush()
        #expect(log.written.isEmpty)
    }
}
