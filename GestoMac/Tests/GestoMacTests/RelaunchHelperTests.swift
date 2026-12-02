import Foundation
import Testing

/// The relaunch helper (issue #195), run for real: the actual shell script, a recorder in place of `/usr/bin/open`,
/// and temporary folders. Nothing here touches an installed app.
@Suite("Relaunch helper")
struct RelaunchHelperTests {
    /// A private folder per test, removed by the test.
    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-relaunch-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A stand-in for `/usr/bin/open` that writes its first argument to `<folder>/opened`.
    private func makeOpener(in folder: URL) throws -> URL {
        let opener = folder.appendingPathComponent("opener.sh")
        try "#!/bin/sh\nprintf '%s' \"$1\" > \"\(folder.path)/opened\"\n".write(to: opener, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: opener.path)
        return opener
    }

    /// The process identifier of a process that has already ended.
    private func endedProcessIdentifier() throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try process.run()
        process.waitUntilExit()
        return process.processIdentifier
    }

    /// Runs the script directly with stdin at /dev/null (so it reads EOF at once) and returns its exit status.
    private func runScript(pid: String, app: String, work: String, open: String, limit: String? = nil) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", RelaunchHelper.script, "gesto-relaunch", pid, app, work, open] + (limit.map { [$0] } ?? [])
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    /// Waits until `condition` holds, for at most five seconds.
    private func waitUntil(_ what: String, _ condition: () -> Bool) async {
        for _ in 0..<500 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("timed out waiting for \(what)")
    }

    private func arguments(pid: Int32, folder: URL, work: URL, opener: URL) -> RelaunchHelper.Arguments {
        RelaunchHelper.Arguments(
            processIdentifier: pid,
            appURL: folder.appendingPathComponent("Gesto.app"),
            workDirectory: work,
            openTool: opener
        )
    }

    /// A work directory of the kind Gesto really uses (`.itemReplacementDirectory`, below `TemporaryItems`): the
    /// script refuses to delete anything else. The caller removes it.
    private func makeWorkDirectory(near folder: URL) throws -> URL {
        try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder, create: true)
    }

    // MARK: waiting for Gesto to quit

    @Test("the helper waits for the end of Gesto's stdin, then cleans up and opens the app")
    func waitsForTheEndOfStdin() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let work = try makeWorkDirectory(near: folder)
        defer { try? FileManager.default.removeItem(at: work) }
        try Data("old app".utf8).write(to: work.appendingPathComponent("Gesto.app"))
        let opener = try makeOpener(in: folder)
        let args = arguments(pid: try endedProcessIdentifier(), folder: folder, work: work, opener: opener)

        let lifeline = try RelaunchHelper.launch(args)
        // Gesto is "still running": its end of the pipe is open, so nothing may have happened.
        try await Task.sleep(for: .milliseconds(400))
        #expect(FileManager.default.fileExists(atPath: work.path))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path))

        // Gesto quits: the kernel closes the pipe.
        try lifeline.close()
        await waitUntil("the work directory to be removed") { !FileManager.default.fileExists(atPath: work.path) }
        await waitUntil("the app to be opened") { FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path) }
        let opened = try String(contentsOf: folder.appendingPathComponent("opened"), encoding: .utf8)
        #expect(opened == args.appURL.path)
    }

    @Test("a process that is still alive after the pipe closed is waited for")
    func waitsForTheProcessToEnd() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let work = try makeWorkDirectory(near: folder)
        defer { try? FileManager.default.removeItem(at: work) }
        let opener = try makeOpener(in: folder)
        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeper.arguments = ["30"]
        try sleeper.run()
        defer { if sleeper.isRunning { sleeper.terminate() } }

        let lifeline = try RelaunchHelper.launch(arguments(pid: sleeper.processIdentifier, folder: folder, work: work, opener: opener))
        try lifeline.close()
        try await Task.sleep(for: .milliseconds(600))
        #expect(FileManager.default.fileExists(atPath: work.path), "the old process is still running")
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path))

        sleeper.terminate()
        await waitUntil("the work directory to be removed") { !FileManager.default.fileExists(atPath: work.path) }
        await waitUntil("the app to be opened") { FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path) }
    }

    // MARK: refusing bad arguments

    @Test("the script refuses what it must not delete or open, and deletes nothing then")
    func refusesBadArguments() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        // A real work directory, so that each case below is refused for its own reason only.
        let keep = try makeWorkDirectory(near: folder)
        defer { try? FileManager.default.removeItem(at: keep) }
        let plain = folder.appendingPathComponent("plain")
        try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
        let opener = try makeOpener(in: folder)
        let pid = String(try endedProcessIdentifier())
        let app = folder.appendingPathComponent("Gesto.app").path
        let appInWork = keep.appendingPathComponent("Gesto.app").path

        let cases: [(pid: String, app: String, work: String, why: String)] = [
            (pid, app, "", "empty work directory"),
            (pid, app, "keep", "relative work directory"),
            (pid, app, plain.path, "work directory that FileManager did not make"),
            (pid, app, folder.path, "the folder that holds the app"),
            (pid, appInWork, keep.path, "work directory that holds the app"),
            (pid, keep.path + ".app", keep.path + ".app", "work directory that is the app"),
            (pid, folder.appendingPathComponent("Gesto").path, keep.path, "app path without .app"),
            (pid, "Gesto.app", keep.path, "relative app path"),
            (pid, "-Gesto.app", keep.path, "app path that looks like an option"),
            ("abc", app, keep.path, "process identifier that is no number"),
            ("", app, keep.path, "empty process identifier"),
        ]
        // A wait limit that is no number is refused too. (An empty one means "missing" and takes the default.)
        #expect(try runScript(pid: pid, app: app, work: keep.path, open: opener.path, limit: "ten") == 2)
        #expect(try runScript(pid: pid, app: app, work: keep.path, open: opener.path, limit: "-5") == 2)
        for case_ in cases {
            // The root as work directory is refused by the script too, but no test passes it: if the script were
            // wrong, `rm -rf` would run on it.
            let status = try runScript(pid: case_.pid, app: case_.app, work: case_.work, open: opener.path)
            #expect(status == 2, "exit status for \(case_.why)")
        }
        #expect(FileManager.default.fileExists(atPath: keep.path))
        #expect(FileManager.default.fileExists(atPath: plain.path))
        #expect(FileManager.default.fileExists(atPath: folder.path))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path))
    }

    @Test("a process that does not end in time leaves the work directory alone")
    func processThatDoesNotEnd() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let work = try makeWorkDirectory(near: folder)
        defer { try? FileManager.default.removeItem(at: work) }
        let opener = try makeOpener(in: folder)
        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeper.arguments = ["30"]
        try sleeper.run()
        defer { sleeper.terminate() }
        // Half a second instead of the ten seconds Gesto uses, so the test stays fast.
        let started = ContinuousClock.now
        let status = try runScript(
            pid: String(sleeper.processIdentifier), app: folder.appendingPathComponent("Gesto.app").path,
            work: work.path, open: opener.path, limit: "5"
        )
        #expect(ContinuousClock.now - started < .seconds(5))
        #expect(status == 1)
        #expect(FileManager.default.fileExists(atPath: work.path))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path))
    }

    // MARK: quoting

    @Test("paths with spaces and shell syntax are used literally, never run")
    func pathsAreNotInterpreted() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let replacement = try makeWorkDirectory(near: folder)
        defer { try? FileManager.default.removeItem(at: replacement) }
        let work = replacement.appendingPathComponent("work dir $(touch pwned) `touch pwned2` ;touch pwned3")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let opener = try makeOpener(in: folder)
        let appURL = folder.appendingPathComponent("Gesto $(touch pwned4) app.app")
        let status = try runScript(pid: String(try endedProcessIdentifier()), app: appURL.path, work: work.path, open: opener.path)
        #expect(status == 0)
        #expect(!FileManager.default.fileExists(atPath: work.path))
        let opened = try String(contentsOf: folder.appendingPathComponent("opened"), encoding: .utf8)
        #expect(opened == appURL.path)
        for name in ["pwned", "pwned2", "pwned3", "pwned4"] {
            #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path), "\(name)")
            #expect(!FileManager.default.fileExists(atPath: FileManager.default.currentDirectoryPath + "/" + name), "\(name)")
        }
    }

    @Test("the arguments are plain values")
    func argumentsAreValues() {
        let url = URL(fileURLWithPath: "/tmp/x")
        let a = RelaunchHelper.Arguments(processIdentifier: 1, appURL: url, workDirectory: url, openTool: url)
        #expect(a == RelaunchHelper.Arguments(processIdentifier: 1, appURL: url, workDirectory: url, openTool: url))
        #expect(a.maximumWaitTenths == 100, "Gesto waits up to ten seconds by default")
        #expect(a != RelaunchHelper.Arguments(processIdentifier: 2, appURL: url, workDirectory: url, openTool: url))
    }
}
