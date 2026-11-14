import GestoCore
import Testing

@MainActor
@Suite("Help bar controller")
struct HelpBarControllerTests {
    private func makeController() -> (HelpBarController, RecordingHelpBarSurface, ManualOneShotTimer, FakeMouseDownMonitor) {
        let surface = RecordingHelpBarSurface()
        let timer = ManualOneShotTimer()
        let monitor = FakeMouseDownMonitor()
        let controller = HelpBarController(surface: surface, timer: timer, mouseDownMonitor: monitor)
        return (controller, surface, timer, monitor)
    }

    @Test("show passes lines, starts monitor and schedules default duration")
    func showPassesLinesStartsMonitorAndSchedulesDefaultDuration() {
        let (controller, surface, timer, monitor) = makeController()
        controller.show(["a", "b"])
        #expect(surface.calls == [.show(["a", "b"])])
        #expect(monitor.starts == 1)
        #expect(timer.pendingDelay == .seconds(4))
        #expect(controller.isVisible)
    }

    @Test("empty lines show nothing")
    func emptyLinesShowNothing() {
        let (controller, surface, timer, monitor) = makeController()
        controller.show([])
        #expect(surface.calls == [])
        #expect(monitor.starts == 0)
        #expect(timer.pendingDelay == nil)
        #expect(!controller.isVisible)
    }

    @Test("empty lines hide a visible bar")
    func emptyLinesHideAVisibleBar() {
        let (controller, surface, _, monitor) = makeController()
        controller.show(["a"])
        controller.show([])
        #expect(surface.calls.last == .hide)
        #expect(monitor.stops == 1)
        #expect(!controller.isVisible)
    }

    @Test("lines are capped at twelve")
    func linesAreCappedAtTwelve() {
        let (controller, surface, _, _) = makeController()
        let lines = (1...15).map { "line \($0)" }
        controller.show(lines)
        #expect(surface.calls == [.show(Array(lines.prefix(12)))])
    }

    @Test("timer hides the bar and stops the monitor")
    func timerHidesTheBarAndStopsTheMonitor() {
        let (controller, surface, timer, monitor) = makeController()
        controller.show(["a"])
        timer.fire()
        #expect(surface.calls.last == .hide)
        #expect(monitor.stops == 1)
        #expect(!controller.isVisible)
    }

    @Test("mouse down hides the bar and cancels the timer")
    func mouseDownHidesTheBarAndCancelsTheTimer() {
        let (controller, surface, timer, monitor) = makeController()
        controller.show(["a"])
        monitor.simulateMouseDown()
        #expect(surface.calls.last == .hide)
        #expect(timer.cancelCount >= 1)
        #expect(timer.pendingDelay == nil)
        #expect(!controller.isVisible)
    }

    @Test("second show replaces content, restarts timer and keeps monitor")
    func secondShowReplacesContentRestartsTimerKeepsMonitor() {
        let (controller, surface, timer, monitor) = makeController()
        controller.show(["a"])
        controller.show(["b", "c"])
        #expect(surface.calls == [.show(["a"]), .show(["b", "c"])])
        #expect(monitor.starts == 1)
        #expect(timer.pendingDelay == .seconds(4))
        #expect(controller.isVisible)
    }

    @Test("hide while hidden is a no-op")
    func hideWhileHiddenIsANoOp() {
        let (controller, surface, _, monitor) = makeController()
        controller.hide()
        #expect(surface.calls.isEmpty)
        #expect(monitor.stops == 0)
    }

    @Test("duration change applies to the next show")
    func durationChangeAppliesToTheNextShow() {
        let (controller, _, timer, _) = makeController()
        controller.show(["a"])
        controller.displayDuration = .seconds(9)
        #expect(timer.pendingDelay == .seconds(4))
        controller.hide()
        controller.show(["b"])
        #expect(timer.pendingDelay == .seconds(9))
    }

    @Test("monitor failure still shows and the timer hides")
    func monitorFailureStillShowsAndTheTimerHides() {
        let (controller, surface, timer, monitor) = makeController()
        monitor.failsToStart = true
        controller.show(["a"])
        #expect(surface.calls == [.show(["a"])])
        #expect(controller.isVisible)
        timer.fire()
        #expect(surface.calls.last == .hide)
        #expect(!controller.isVisible)
    }

    @Test("stale mouse down after hide does nothing")
    func staleMouseDownAfterHideDoesNothing() {
        let (controller, surface, _, monitor) = makeController()
        controller.show(["a"])
        controller.hide()
        #expect(surface.calls == [.show(["a"]), .hide])
        monitor.simulateMouseDown()
        #expect(surface.calls == [.show(["a"]), .hide])
    }
}
