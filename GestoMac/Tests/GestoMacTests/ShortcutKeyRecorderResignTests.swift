import AppKit
import GestoCore
import Testing

/// A recording ends when Gesto is no longer the active app.
@MainActor
@Suite("Shortcut recording and app activation")
struct ShortcutKeyRecorderResignTests {
    private final class Log {
        var events: [ShortcutKeyRecorder.Event] = []
    }

    private let fake = FakeShortcutKeyDriver()
    private let center = NotificationCenter()

    private func resignActive() {
        center.post(name: NSApplication.didResignActiveNotification, object: nil)
    }

    @Test func resigningActiveCancelsTheRecordingOnce() {
        let log = Log()
        let recorder = ShortcutKeyRecorder(driver: fake.driver, notificationCenter: center)
        #expect(recorder.start { log.events.append($0) })
        resignActive()
        resignActive()
        #expect(log.events == [.cancelled])
        #expect(!recorder.isRecording)
        #expect(!fake.isInstalled)
    }

    @Test func nothingIsReportedOutsideARecording() {
        let log = Log()
        let recorder = ShortcutKeyRecorder(driver: fake.driver, notificationCenter: center)
        resignActive()
        _ = recorder.start { log.events.append($0) }
        recorder.stop()
        resignActive()
        fake.failsToInstall = true
        _ = recorder.start { log.events.append($0) }
        resignActive()
        #expect(log.events.isEmpty)
    }

    @Test func aReplacedRecordingReportsOnlyToTheNewReceiver() {
        let first = Log()
        let second = Log()
        let recorder = ShortcutKeyRecorder(driver: fake.driver, notificationCenter: center)
        _ = recorder.start { first.events.append($0) }
        _ = recorder.start { second.events.append($0) }
        resignActive()
        #expect(first.events.isEmpty)
        #expect(second.events == [.cancelled])
    }

    @Test func theGestureDialogDropsItsRecordingAndKeepsTheAction() {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let model = NewGestureModel(
            scope: .global, settings: settings, defaults: .globalDefaults,
            appPicker: FakeApplicationPicker(), driver: fake.driver, notificationCenter: center
        )
        model.choose(.builtIn(.copy))
        model.toggleRecording()
        resignActive()
        #expect(!model.isRecording)
        #expect(model.actionMessage == nil)
        #expect(model.action == .existing(.builtIn(.copy)))
    }

    @Test func theShortcutSectionDropsItsRecordingAndHint() {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let model = UserShortcutsSettingsModel(
            settings: settings, bundledBundleIdentifiers: [], driver: fake.driver, notificationCenter: center
        )
        model.toggleRecording(for: .draft)
        resignActive()
        #expect(!model.isRecording)
        #expect(model.hint == nil)
        #expect(!fake.isInstalled)
    }
}
