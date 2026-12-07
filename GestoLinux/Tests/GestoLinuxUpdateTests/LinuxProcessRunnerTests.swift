#if os(Linux)
import Foundation
import Testing
@testable import GestoLinuxUpdate

@Suite("LinuxProcessRunner")
struct LinuxProcessRunnerTests {
    private let environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin"]

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-runner-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    @Test("the exit status of the tool is returned")
    func runnerReturnsTheExitStatus() async throws {
        let success = try await LinuxProcessRunner.run("/bin/sh", arguments: ["-c", "exit 0"], environment: environment, standardOutput: nil)
        let failure = try await LinuxProcessRunner.run("/bin/sh", arguments: ["-c", "exit 7"], environment: environment, standardOutput: nil)
        #expect(success == 0)
        #expect(failure == 7)
    }

    @Test("standard output goes to the file, and only exactly the given environment is passed")
    func runnerWritesStdoutToAFile() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("out")
        let status = try await LinuxProcessRunner.run(
            "/bin/sh", arguments: ["-c", "echo hello; echo \"$HOME|$LC_ALL\""], environment: environment, standardOutput: file
        )
        #expect(status == 0)
        #expect(try String(contentsOf: file, encoding: .utf8) == "hello\n|C\n")
    }

    @Test("the output file is readable by the owner only, also when it existed with wider rights")
    func runnerOutputFileIsOwnerOnly() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("out")
        #expect(FileManager.default.createFile(atPath: file.path, contents: Data("old".utf8), attributes: [.posixPermissions: 0o644]))
        _ = try await LinuxProcessRunner.run("/bin/sh", arguments: ["-c", "echo x"], environment: environment, standardOutput: file)
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect(try String(contentsOf: file, encoding: .utf8) == "x\n")
    }

    @Test("cancelling the task terminates the process")
    func cancellationTerminatesTheProcess() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let pidFile = root.appendingPathComponent("pid")
        let started = ContinuousClock.now
        let task = Task {
            try await LinuxProcessRunner.run(
                "/bin/sh", arguments: ["-c", "echo $$ > '\(pidFile.path)'; exec sleep 30"], environment: environment, standardOutput: nil
            )
        }
        let deadline = ContinuousClock.now + .seconds(5)
        while !FileManager.default.fileExists(atPath: pidFile.path), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        // Give the shell time to finish writing the pid and exec.
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(ContinuousClock.now - started < .seconds(20))
        let pid = try #require(Int32(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        // The process is gone (or a zombie that was already reaped): signal 0 fails with ESRCH.
        #expect(kill(pid, 0) == -1)
    }

    @Test("a task that is already cancelled starts nothing")
    func aCancelledTaskStartsNothing() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let marker = root.appendingPathComponent("ran")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await LinuxProcessRunner.run(
                "/bin/sh", arguments: ["-c", "touch '\(marker.path)'"], environment: environment, standardOutput: nil
            )
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }

    @Test("a tool that cannot be started throws")
    func missingToolThrows() async {
        await #expect(throws: (any Error).self) {
            _ = try await LinuxProcessRunner.run("/no/such/tool", arguments: [], environment: [:], standardOutput: nil)
        }
    }
}
#endif
