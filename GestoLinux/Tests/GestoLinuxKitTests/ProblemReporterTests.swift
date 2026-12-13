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
}
