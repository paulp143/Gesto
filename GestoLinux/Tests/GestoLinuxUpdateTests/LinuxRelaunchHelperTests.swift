#if os(Linux)
import Foundation
import GestoLinuxKit
import Testing
@testable import GestoLinuxUpdate

@Suite("LinuxRelaunchHelper")
struct LinuxRelaunchHelperTests {
    private struct Setup {
        let root: URL
        var lock: URL { root.appendingPathComponent("gesto.lock") }
        var work: URL { root.appendingPathComponent(".gesto-update-aB3dE9") }
        var gesto: URL { root.appendingPathComponent("opt/bin/gesto") }
        var marker: URL { root.appendingPathComponent("started") }

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-relaunch-\(UUID().uuidString)")
            let files = FileManager.default
            try files.createDirectory(at: work, withIntermediateDirectories: true)
            try "old".write(to: work.appendingPathComponent("old-file"), atomically: true, encoding: .utf8)
            try files.createDirectory(at: gesto.deletingLastPathComponent(), withIntermediateDirectories: true)
            // The fake Gesto records that it started, whether the work folder was already gone, and its stdin.
            try "#!/bin/sh\nif [ -e '\(work.path)' ]; then echo present > '\(marker.path)'; else echo gone > '\(marker.path)'; fi\n"
                .write(to: gesto, atomically: true, encoding: .utf8)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: gesto.path)
        }

        func runScript(_ arguments: [String]) throws -> Int32 {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", LinuxRelaunchScript.text, "gesto-relaunch"] + arguments
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        }

        var goodArguments: [String] { [lock.path, gesto.path, work.path, "5"] }
        func cleanUp() { try? FileManager.default.removeItem(at: root) }
    }

    // Synchronous on purpose: this test holds the lock the script waits for. With `await Task.sleep` it only went on
    // once a thread of the cooperative pool was free, and other tests block those threads in `waitUntilExit()`. In
    // CI the script's 5 seconds were over before the lock was released.
    @Test("the script waits for the lock, removes the work folder and then starts Gesto")
    func scriptWaitsForTheLockThenRemovesTheWorkDirectoryAndStartsGesto() throws {
        let setup = try Setup()
        defer { setup.cleanUp() }
        // The old Gesto holds the lock. Close-on-exec like the daemon's: a process that another test starts at this
        // moment could otherwise inherit the descriptor and keep the lock after the `close` below.
        let descriptor = open(setup.lock.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        #expect(descriptor >= 0)
        #expect(flock(descriptor, LOCK_EX) == 0)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", LinuxRelaunchScript.text, "gesto-relaunch"] + setup.goodArguments
        process.standardInput = FileHandle.nullDevice
        try process.run()
        // While the lock is held, nothing has happened: the work folder is still there and Gesto has not started.
        Thread.sleep(forTimeInterval: 0.5)
        #expect(FileManager.default.fileExists(atPath: setup.work.path))
        #expect(!FileManager.default.fileExists(atPath: setup.marker.path))
        close(descriptor) // the old Gesto quits
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        #expect(!FileManager.default.fileExists(atPath: setup.work.path))
        #expect(try String(contentsOf: setup.marker, encoding: .utf8) == "gone\n")
    }

    @Test("a timeout while waiting for the lock leaves the work folder and starts nothing")
    func timeoutLeavesEverything() throws {
        let setup = try Setup()
        defer { setup.cleanUp() }
        let descriptor = open(setup.lock.path, O_RDWR | O_CREAT, 0o600)
        defer { close(descriptor) }
        #expect(flock(descriptor, LOCK_EX) == 0)
        let status = try setup.runScript([setup.lock.path, setup.gesto.path, setup.work.path, "1"])
        #expect(status == 1)
        #expect(FileManager.default.fileExists(atPath: setup.work.path))
        #expect(!FileManager.default.fileExists(atPath: setup.marker.path))
    }

    @Test("the script refuses arguments of the wrong shape and changes nothing")
    func scriptRefusesArgumentsOfTheWrongShape() throws {
        let setup = try Setup()
        defer { setup.cleanUp() }
        let good = setup.goodArguments
        func variant(_ index: Int, _ value: String) -> [String] {
            var copy = good
            copy[index] = value
            return copy
        }
        let cases: [[String]] = [
            variant(0, "relative/gesto.lock"), variant(0, setup.root.path + "/other.lock"),
            variant(1, "bin/gesto"), variant(1, setup.root.path + "/opt/bin/other"),
            variant(2, setup.root.path + "/not-a-work-dir"), variant(2, setup.root.path + "/.gesto-update-short"),
            variant(3, "0"), variant(3, "1000"), variant(3, "abc"), variant(3, ""), variant(3, "5; id"),
            // Gesto inside the work folder would be deleted before it starts.
            [good[0], setup.work.path + "/bin/gesto", good[2], good[3]],
        ]
        for arguments in cases {
            #expect(try setup.runScript(arguments) == 2, "\(arguments)")
        }
        #expect(FileManager.default.fileExists(atPath: setup.work.path))
        #expect(!FileManager.default.fileExists(atPath: setup.marker.path))
    }

    @Test("launch starts the script detached and it finishes the job")
    func launchStartsTheScriptDetached() async throws {
        let setup = try Setup()
        defer { setup.cleanUp() }
        try LinuxRelaunchHelper.launch(LinuxRelaunchHelper.Arguments(
            lockFile: setup.lock.path, gestoExecutable: setup.gesto.path, workDirectory: setup.work.path, maximumWaitSeconds: 5
        ))
        let deadline = ContinuousClock.now + .seconds(10)
        while !FileManager.default.fileExists(atPath: setup.marker.path), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(FileManager.default.fileExists(atPath: setup.marker.path))
        #expect(!FileManager.default.fileExists(atPath: setup.work.path))
    }

    @Test("the relaunch environment drops the GTK overrides and keeps the rest")
    func relaunchEnvironmentDropsGtkOverrides() {
        let result = LinuxRelaunchHelper.environment(from: [
            "GSK_RENDERER": "cairo", "GDK_BACKEND": "x11", "DISPLAY": ":0", "HOME": "/home/x",
        ])
        #expect(result == ["DISPLAY": ":0", "HOME": "/home/x"])
    }
}
#endif
