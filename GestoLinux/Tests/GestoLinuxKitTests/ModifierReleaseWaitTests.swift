import GestoCore
import Testing
@testable import GestoLinuxKit

@MainActor
private final class ManualTimer: LinuxOneShotTimer {
    private var action: (@MainActor () -> Void)?

    func schedule(afterMilliseconds: Int, _ action: @escaping @MainActor () -> Void) { self.action = action }
    func cancel() { action = nil }
    func fire() {
        let pending = action
        action = nil
        pending?()
    }
}

@MainActor
private final class Log {
    var entries: [String] = []
    var timers: [ManualTimer] = []
}

/// The waiting actions of the X11 trigger keys, without any display.
@MainActor
@Suite("Modifier release wait")
struct ModifierReleaseWaitTests {
    private let log = Log()

    private func makeWait() -> ModifierReleaseWait {
        let log = log
        return ModifierReleaseWait(
            makeTimer: {
                let timer = ManualTimer()
                log.timers.append(timer)
                return timer
            },
            onTimeout: { log.entries.append("timeout") }
        )
    }

    private func add(_ name: String, to wait: ModifierReleaseWait, held: PointerModifiers?) {
        let log = log
        wait.wait(for: [.control], held: held) { log.entries.append(name) }
    }

    @Test func runsAtOnceWithoutAHeldModifier() {
        let wait = makeWait()
        add("first", to: wait, held: [])
        #expect(log.entries == ["first"])
        #expect(!wait.isWaiting)
    }

    @Test func theActionsRunInTheirOrderOnceTheModifiersAreUp() {
        let wait = makeWait()
        add("first", to: wait, held: [.control])
        add("second", to: wait, held: [.control])
        wait.modifiersChanged(held: [.control, .option])
        #expect(log.entries.isEmpty)
        #expect(wait.isWaiting)
        wait.modifiersChanged(held: [.option])
        wait.modifiersChanged(held: [])
        #expect(log.entries == ["first", "second"])
        #expect(!wait.isWaiting)
    }

    @Test func aDropLeavesNothingToRun() {
        let wait = makeWait()
        add("first", to: wait, held: [.control])
        wait.drop()
        #expect(!wait.isWaiting)
        wait.modifiersChanged(held: [])
        add("second", to: wait, held: [])
        #expect(log.entries == ["second"])
    }

    @Test func theTimeLimitDropsTheActionsAndSaysSo() {
        let wait = makeWait()
        add("first", to: wait, held: [.control])
        log.timers.last?.fire()
        #expect(log.entries == ["timeout"])
        #expect(!wait.isWaiting)
    }

    /// An action that changes the window itself drops what waits by then: the ones that already run stay.
    @Test func aDropByTheFirstActionDoesNotStopTheOthers() {
        let wait = makeWait()
        let log = log
        wait.wait(for: [.control], held: [.control]) {
            log.entries.append("first")
            wait.drop()
        }
        add("second", to: wait, held: [.control])
        wait.modifiersChanged(held: [])
        #expect(log.entries == ["first", "second"])
    }
}
