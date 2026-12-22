import GestoCore
import Testing
@testable import GestoLinuxKit

@MainActor
@Suite("ProblemReporter")
struct ProblemReporterTests {
    final class Sink {
        var delivered: [LinuxProblem] = []
    }

    nonisolated static let allProblems: [LinuxProblem] = [
        .inputAccessMissing(.setupNeeded),
        .inputAccessMissing(.uinputMissing),
        .inputAccessMissing(.reloginNeeded),
        .keyboardUnavailable,
        .keyboardWriteFailed,
        .readerStopped,
    ]

    @Test func reportsOnceUntilResolved() {
        let sink = Sink()
        let reporter = ProblemReporter { sink.delivered.append($0) }
        reporter.report(.keyboardWriteFailed)
        reporter.report(.keyboardWriteFailed)
        #expect(sink.delivered == [.keyboardWriteFailed])
        #expect(reporter.active == [.keyboardWriteFailed])
    }

    @Test func resolveAllowsReportAgain() {
        let sink = Sink()
        let reporter = ProblemReporter { sink.delivered.append($0) }
        reporter.report(.readerStopped)
        reporter.resolve(.readerStopped)
        #expect(reporter.active.isEmpty)
        reporter.report(.readerStopped)
        #expect(sink.delivered == [.readerStopped, .readerStopped])
    }

    @Test func distinctProblemsBothDelivered() {
        let sink = Sink()
        let reporter = ProblemReporter { sink.delivered.append($0) }
        reporter.report(.keyboardUnavailable)
        reporter.report(.inputAccessMissing(.setupNeeded))
        #expect(sink.delivered == [.keyboardUnavailable, .inputAccessMissing(.setupNeeded)])
    }

    @Test func resolveInputAccessClearsOnlyAccessProblems() {
        let reporter = ProblemReporter { _ in }
        reporter.report(.inputAccessMissing(.setupNeeded))
        reporter.report(.inputAccessMissing(.reloginNeeded))
        reporter.report(.keyboardUnavailable)
        reporter.resolveInputAccess()
        #expect(reporter.active == [.keyboardUnavailable])
    }

    @Test(arguments: allProblems)
    func everyProblemHasTitleAndBody(problem: LinuxProblem) {
        #expect(!problem.title.isEmpty)
        #expect(!problem.body(executablePath: "/usr/bin/gesto").isEmpty)
    }

    @Test func inputAccessProblemForwardsExecutablePath() {
        let problem = LinuxProblem.inputAccessMissing(.setupNeeded)
        #expect(problem.body(executablePath: "/usr/bin/gesto").contains("sudo /usr/share/gesto/setup-permissions.sh"))
    }

    @Test func triggerUnavailableNamesTheFallback() {
        #expect(LinuxProblem.triggerUnavailable.title == "Der Auslöser funktioniert nicht")
        #expect(LinuxProblem.triggerUnavailable.body(executablePath: "/x").contains("Rechtsklick ziehen"))
    }

    @Test func triggerUnavailableBlamesTheSessionNotX11() {
        let body = LinuxProblem.triggerUnavailable.body(executablePath: "/x")
        #expect(body.contains("Sitzung"))
        #expect(!body.contains("X11"))
    }

    @Test func aTriggerThatCannotRunIsReportedAndResolvedOnceItCan() {
        let sink = Sink()
        let reporter = ProblemReporter { sink.delivered.append($0) }
        let wanted = GestureTrigger.optionPrimaryButtonDrag
        reporter.triggerApplied(LinuxTriggerMapping.effective(wanted, availability: .available([])), wanted: wanted)
        #expect(sink.delivered == [.triggerUnavailable])
        reporter.triggerApplied(LinuxTriggerMapping.effective(wanted, availability: .available([.modifiedButtons])), wanted: wanted)
        #expect(reporter.active.isEmpty)
    }

    @Test func aPendingProviderReportsNothing() {
        let sink = Sink()
        let reporter = ProblemReporter { sink.delivered.append($0) }
        let wanted = GestureTrigger.optionPrimaryButtonDrag
        reporter.triggerApplied(LinuxTriggerMapping.effective(wanted, availability: .pending), wanted: wanted)
        #expect(sink.delivered.isEmpty)
        #expect(reporter.active.isEmpty)
    }

    /// The lock screen disconnects the provider: an open report stays open, so it is not delivered a second time.
    @Test func aPendingProviderKeepsAnOpenReport() {
        let sink = Sink()
        let reporter = ProblemReporter { sink.delivered.append($0) }
        let wanted = GestureTrigger.optionPrimaryButtonDrag
        for availability in [TriggerAvailability.available([]), .pending, .available([])] {
            reporter.triggerApplied(LinuxTriggerMapping.effective(wanted, availability: availability), wanted: wanted)
        }
        #expect(sink.delivered == [.triggerUnavailable])
    }
}
