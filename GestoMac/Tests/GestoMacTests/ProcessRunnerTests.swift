import Foundation
import Testing

/// Runs real system tools; none of them touches anything outside the process (issue #194).
@Suite("Process runner")
struct ProcessRunnerTests {
    private let trueTool = URL(fileURLWithPath: "/usr/bin/true")
    private let falseTool = URL(fileURLWithPath: "/usr/bin/false")
    private let sleepTool = URL(fileURLWithPath: "/bin/sleep")

    @Test("the exit status of the tool is returned")
    func exitStatus() async throws {
        #expect(try await ProcessRunner.run(trueTool, arguments: []) == 0)
        #expect(try await ProcessRunner.run(falseTool, arguments: []) == 1)
    }

    @Test("arguments reach the tool")
    func arguments() async throws {
        // `test -d` answers with its exit status: 0 for a directory, 1 otherwise.
        let test = URL(fileURLWithPath: "/bin/test")
        #expect(try await ProcessRunner.run(test, arguments: ["-d", "/"]) == 0)
        #expect(try await ProcessRunner.run(test, arguments: ["-d", "/no/such/folder"]) == 1)
    }

    @Test("a tool that does not exist throws")
    func missingTool() async {
        let missing = URL(fileURLWithPath: "/no/such/tool")
        await #expect(throws: (any Error).self) {
            _ = try await ProcessRunner.run(missing, arguments: [])
        }
    }

    @Test("cancelling the task stops the process and throws CancellationError")
    func cancelStopsTheProcess() async throws {
        let sleeper = sleepTool
        let task = Task { try await ProcessRunner.run(sleeper, arguments: ["30"]) }
        try await Task.sleep(for: .milliseconds(200))
        let started = ContinuousClock.now
        task.cancel()
        let result = await task.result
        #expect(ContinuousClock.now - started < .seconds(5))
        if case .failure(let error) = result {
            #expect(error is CancellationError)
        } else {
            Issue.record("a cancelled run must not succeed")
        }
    }

    @Test("a task that is cancelled before it starts runs nothing")
    func cancelledBeforeStart() async {
        let sleeper = sleepTool
        let task = Task { try await ProcessRunner.run(sleeper, arguments: ["30"]) }
        task.cancel()
        let started = ContinuousClock.now
        let result = await task.result
        #expect(ContinuousClock.now - started < .seconds(5))
        if case .failure(let error) = result {
            #expect(error is CancellationError)
        } else {
            Issue.record("a cancelled run must not succeed")
        }
    }
}
