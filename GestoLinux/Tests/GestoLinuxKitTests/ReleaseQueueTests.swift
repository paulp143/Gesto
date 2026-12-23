import Testing
@testable import GestoLinuxKit

/// The actions that wait for the modifiers of a trigger to come up (issue #282).
@MainActor
@Suite("Release queue")
struct ReleaseQueueTests {
    private final class Timer: LinuxOneShotTimer {
        var milliseconds: Int?
        var isCancelled = false
        var action: (@MainActor () -> Void)?

        func schedule(afterMilliseconds: Int, _ action: @escaping @MainActor () -> Void) {
            milliseconds = afterMilliseconds
            self.action = action
        }

        func cancel() {
            isCancelled = true
            action = nil
        }
    }

    private final class Record {
        var timers: [Timer] = []
        var ran: [String] = []
        var timeouts = 0
    }

    private func queue(_ record: Record) -> ReleaseQueue {
        ReleaseQueue(
            makeTimer: {
                let timer = Timer()
                record.timers.append(timer)
                return timer
            },
            onTimeout: { record.timeouts += 1 }
        )
    }

    @Test func theActionsRunOnceInTheirOrder() {
        let record = Record()
        let queue = queue(record)
        queue.append { record.ran.append("a") }
        queue.append { record.ran.append("b") }
        #expect(record.ran.isEmpty)
        queue.run()
        queue.run()
        #expect(record.ran == ["a", "b"])
        #expect(queue.isEmpty)
        #expect(record.timers.allSatisfy { $0.isCancelled })
    }

    @Test func droppedActionsNeverRun() {
        let record = Record()
        let queue = queue(record)
        queue.append { record.ran.append("a") }
        queue.drop()
        queue.run()
        #expect(record.ran.isEmpty)
    }

    @Test func theTimeLimitCountsFromTheLastActionAndDropsAll() {
        let record = Record()
        let queue = queue(record)
        queue.append { record.ran.append("a") }
        queue.append { record.ran.append("b") }
        #expect(record.timers.count == 2)
        #expect(record.timers[0].isCancelled)
        #expect(record.timers[1].milliseconds == ReleaseQueue.timeoutMilliseconds)
        record.timers[1].action?()
        #expect(record.timeouts == 1)
        queue.run()
        #expect(record.ran.isEmpty)
    }

    @Test func thereIsAnUpperLimitOfWaitingActions() {
        let record = Record()
        let queue = queue(record)
        for index in 0..<(ReleaseQueue.maximumActions + 3) { queue.append { record.ran.append("\(index)") } }
        queue.run()
        #expect(record.ran == (0..<ReleaseQueue.maximumActions).map { "\($0)" })
    }

    @Test func anActionAddedWhileRunningWaitsAnew() {
        let record = Record()
        let queue = queue(record)
        queue.append {
            record.ran.append("a")
            queue.append { record.ran.append("b") }
        }
        queue.run()
        #expect(record.ran == ["a"])
        #expect(!queue.isEmpty)
    }
}
