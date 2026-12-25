import GestoCore
import Testing

@MainActor
@Suite("Shortcut key recorder")
struct ShortcutKeyRecorderTests {
    private final class Log {
        var events: [ShortcutKeyRecorder.Event] = []
        var installedAtReport: [Bool] = []
    }

    private let fake = FakeShortcutKeyDriver()
    private let log = Log()

    private func start(_ recorder: ShortcutKeyRecorder) -> Bool {
        recorder.start { [fake, log] event in
            log.events.append(event)
            log.installedAtReport.append(fake.isInstalled)
        }
    }

    @Test func anAcceptedCombinationEndsTheRecordingBeforeItIsReported() throws {
        let recorder = ShortcutKeyRecorder(driver: fake.driver)
        #expect(start(recorder))
        #expect(recorder.isRecording)
        #expect(fake.send(.key(character: "k", modifiers: .command)))
        #expect(log.events == [.accepted(try #require(KeyCombination(key: "k", modifiers: .command)))])
        #expect(log.installedAtReport == [false])
        #expect(!recorder.isRecording)
    }

    @Test func aRejectedKeyReportsItsHintAndKeepsRecording() {
        let recorder = ShortcutKeyRecorder(driver: fake.driver)
        _ = start(recorder)
        #expect(fake.send(.key(character: "k", modifiers: [])))
        #expect(fake.send(.key(character: nil, modifiers: .command)))
        #expect(log.events == [
            .rejected(hint: UserShortcutsSettingsModel.missingModifierHint),
            .rejected(hint: UserShortcutsSettingsModel.unsupportedKeyHint),
        ])
        #expect(recorder.isRecording)
        #expect(fake.isInstalled)
        recorder.stop()
    }

    @Test func escapeCancels() {
        let recorder = ShortcutKeyRecorder(driver: fake.driver)
        _ = start(recorder)
        #expect(fake.send(.escape))
        #expect(log.events == [.cancelled])
        #expect(log.installedAtReport == [false])
        #expect(!recorder.isRecording)
    }

    @Test func stoppingReportsNothingAndIsIdempotent() {
        let recorder = ShortcutKeyRecorder(driver: fake.driver)
        _ = start(recorder)
        recorder.stop()
        recorder.stop()
        #expect(!recorder.isRecording)
        #expect(!fake.isInstalled)
        #expect(fake.removeCount == 1)
        #expect(log.events.isEmpty)
    }

    @Test func aMonitorThatCannotStartIsReportedByStart() {
        fake.failsToInstall = true
        let recorder = ShortcutKeyRecorder(driver: fake.driver)
        #expect(!start(recorder))
        #expect(!recorder.isRecording)
    }

    @Test func aNewStartReplacesTheRunningRecordingSilently() {
        let recorder = ShortcutKeyRecorder(driver: fake.driver)
        _ = start(recorder)
        _ = start(recorder)
        #expect(fake.installCount == 2)
        #expect(fake.removeCount == 1)
        #expect(log.events.isEmpty)
        recorder.stop()
    }
}
