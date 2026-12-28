import CoreGraphics
import Foundation
import GestoCore
import Testing

@MainActor
private final class FakeMouseDownTapDriver {
    private(set) var installs = 0
    private(set) var removes = 0
    var failsToInstall = false

    var driver: MouseDownTapDriver {
        MouseDownTapDriver(
            install: { _, _ in
                self.installs += 1
                return self.failsToInstall ? nil : NSObject()
            },
            remove: { _ in
                self.removes += 1
            }
        )
    }
}

@MainActor
@Suite("System mouse-down monitor")
struct SystemMouseDownMonitorTests {
    @Test("start installs once")
    func startInstallsOnce() {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        let ok = monitor.start {}
        #expect(ok)
        #expect(fake.installs == 1)
        #expect(monitor.isInstalled)
    }

    @Test("start twice installs once and replaces the handler")
    func startTwiceInstallsOnceAndReplacesTheHandler() {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        var firstCalled = false
        var secondCalled = false
        _ = monitor.start { firstCalled = true }
        _ = monitor.start { secondCalled = true }
        #expect(fake.installs == 1)
        monitor.process(type: .leftMouseDown)
        #expect(!firstCalled)
        #expect(secondCalled)
    }

    @Test("stop removes the tap")
    func stopRemovesTheTap() {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        _ = monitor.start {}
        monitor.stop()
        #expect(fake.removes == 1)
        #expect(!monitor.isInstalled)
    }

    @Test("stop while stopped does nothing")
    func stopWhileStoppedDoesNothing() {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        monitor.stop()
        #expect(fake.removes == 0)
    }

    @Test("failed install returns false")
    func failedInstallReturnsFalse() {
        let fake = FakeMouseDownTapDriver()
        fake.failsToInstall = true
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        var called = false
        let ok = monitor.start { called = true }
        #expect(!ok)
        #expect(!monitor.isInstalled)
        monitor.process(type: .leftMouseDown)
        #expect(!called)
    }

    @Test("left and other down call the handler", arguments: [CGEventType.leftMouseDown, .otherMouseDown])
    func leftAndOtherDownCallTheHandler(type: CGEventType) {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        var called = false
        _ = monitor.start { called = true }
        monitor.process(type: type)
        #expect(called)
    }

    @Test("other events are ignored", arguments: [CGEventType.rightMouseDown, .mouseMoved, .keyDown, .leftMouseUp])
    func otherEventsAreIgnored(type: CGEventType) {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        var called = false
        _ = monitor.start { called = true }
        monitor.process(type: type)
        #expect(!called)
    }

    @Test("tap disabled calls the handler", arguments: [CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput])
    func tapDisabledCallsTheHandler(type: CGEventType) {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        var called = false
        _ = monitor.start { called = true }
        monitor.process(type: type)
        #expect(called)
    }

    @Test("stop inside the callback is deferred")
    func stopInsideTheCallbackIsDeferred() async {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        _ = monitor.start {
            monitor.stop()
        }
        monitor.process(type: .leftMouseDown)
        #expect(fake.removes == 0)
        // Drain the MainActor task queued inside stop() deterministically.
        await Task { @MainActor in }.value
        #expect(fake.removes == 1)
    }

    @Test("restart before the deferred removal keeps the tap")
    func restartBeforeTheDeferredRemovalKeepsTheTap() async {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        _ = monitor.start {
            monitor.stop()
            _ = monitor.start {}
        }
        monitor.process(type: .leftMouseDown)
        #expect(fake.removes == 0)
        await Task { @MainActor in }.value
        #expect(fake.removes == 0)
        #expect(fake.installs == 1)
    }

    @Test("changed triggers reinstall an installed tap once")
    func changedTriggersReinstall() {
        let fake = FakeMouseDownTapDriver()
        let monitor = SystemMouseDownMonitor(driver: fake.driver)
        _ = monitor.start {}
        monitor.setTriggers(GestureTriggers(.secondaryButtonDrag))
        #expect(fake.installs == 1)
        monitor.setTriggers(GestureTriggers(.secondaryButtonDrag, second: .middleButtonDrag))
        #expect(fake.removes == 1)
        #expect(fake.installs == 2)
        #expect(monitor.isInstalled)
    }
}
