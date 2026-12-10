#if os(Linux)
import Testing
@testable import GestoLinuxSystem

@MainActor
@Suite("TaskOneShotTimer")
struct TaskOneShotTimerTests {
    private final class Counter {
        var fired: [String] = []
    }

    @Test func firesOnceAfterTheDelay() async {
        let timer = TaskOneShotTimer()
        let counter = Counter()
        timer.schedule(afterMilliseconds: 20) { counter.fired.append("a") }
        #expect(await eventually { counter.fired == ["a"] })
        try? await Task.sleep(nanoseconds: 80_000_000)
        #expect(counter.fired == ["a"])
    }

    @Test func cancelPreventsTheAction() async {
        let timer = TaskOneShotTimer()
        let counter = Counter()
        timer.schedule(afterMilliseconds: 30) { counter.fired.append("a") }
        timer.cancel()
        try? await Task.sleep(nanoseconds: 120_000_000)
        #expect(counter.fired.isEmpty)
    }

    @Test func aSecondScheduleReplacesTheFirst() async {
        let timer = TaskOneShotTimer()
        let counter = Counter()
        timer.schedule(afterMilliseconds: 40) { counter.fired.append("first") }
        timer.schedule(afterMilliseconds: 40) { counter.fired.append("second") }
        #expect(await eventually { counter.fired == ["second"] })
        try? await Task.sleep(nanoseconds: 120_000_000)
        #expect(counter.fired == ["second"])
    }

    @Test func cancelInsideTheActionLeavesTheTimerReusable() async {
        let timer = TaskOneShotTimer()
        let counter = Counter()
        timer.schedule(afterMilliseconds: 10) {
            counter.fired.append("first")
            timer.cancel()
        }
        #expect(await eventually { counter.fired == ["first"] })
        timer.schedule(afterMilliseconds: 10) { counter.fired.append("second") }
        #expect(await eventually { counter.fired == ["first", "second"] })
    }
}
#endif
