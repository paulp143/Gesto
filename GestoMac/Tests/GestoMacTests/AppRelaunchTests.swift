import Foundation
import Testing

/// The relaunch after a language change (issue #262), run for real: the actual shell script, a recorder in place of
/// `/usr/bin/open`, and temporary folders. Nothing here touches an installed app.
@Suite("App relaunch")
struct AppRelaunchTests {
    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-app-relaunch-tests-\(UUID().uuidString)")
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

    private func endedProcessIdentifier() throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try process.run()
        process.waitUntilExit()
        return process.processIdentifier
    }

    /// Runs the script with stdin at /dev/null (end of file at once) and returns its exit status.
    private func runScript(pid: String, app: String, open: String, limit: String? = nil) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", AppRelaunch.script, "gesto-relaunch", pid, app, open] + (limit.map { [$0] } ?? [])
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    @Test("Arguments that must not be acted on are refused with status 2")
    func refusesBadArguments() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let opener = try makeOpener(in: folder).path
        #expect(try runScript(pid: "abc", app: "/Applications/Gesto.app", open: opener) == 2)
        #expect(try runScript(pid: "", app: "/Applications/Gesto.app", open: opener) == 2)
        #expect(try runScript(pid: "123", app: "relative/Gesto.app", open: opener) == 2)
        #expect(try runScript(pid: "123", app: "/Applications/Gesto", open: opener) == 2)
        #expect(try runScript(pid: "123", app: "/Applications/Gesto.app", open: "opener.sh") == 2)
        #expect(try runScript(pid: "123", app: "/Applications/Gesto.app", open: opener, limit: "x") == 2)
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path))
    }

    @Test("When Gesto is gone the app is opened")
    func opensTheApp() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let opener = try makeOpener(in: folder)
        let app = folder.appendingPathComponent("Gesto.app").path
        let status = try runScript(pid: String(try endedProcessIdentifier()), app: app, open: opener.path)
        #expect(status == 0)
        #expect(try String(contentsOf: folder.appendingPathComponent("opened"), encoding: .utf8) == app)
    }

    @Test("When Gesto still runs after the wait the script gives up with status 1 and opens nothing")
    func givesUp() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let opener = try makeOpener(in: folder)
        // This test process runs for the whole wait; one tenth of a second keeps the test short.
        let status = try runScript(
            pid: String(ProcessInfo.processInfo.processIdentifier),
            app: folder.appendingPathComponent("Gesto.app").path,
            open: opener.path,
            limit: "1"
        )
        #expect(status == 1)
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path))
    }

    @Test("launch waits for the end of the pipe, then opens the app")
    func launchWaitsForTheLifeline() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let opener = try makeOpener(in: folder)
        let app = folder.appendingPathComponent("Gesto.app")
        let lifeline = try AppRelaunch.launch(.init(
            processIdentifier: try endedProcessIdentifier(), appURL: app, openTool: opener
        ))
        // The pipe is still open: the helper has not read the end of file, so it has not opened anything yet.
        try await Task.sleep(for: .milliseconds(300))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path))
        try lifeline.close()
        for _ in 0..<500 {
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(try String(contentsOf: folder.appendingPathComponent("opened"), encoding: .utf8) == app.path)
    }

    @Test("An empty tool is refused with status 2")
    func refusesEmptyArguments() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let opener = try makeOpener(in: folder).path
        #expect(try runScript(pid: "123", app: "/Applications/Gesto.app", open: "") == 2)
    }

    @Test("A wait limit of 0 gives up at once while Gesto still runs")
    func zeroLimitGivesUpAtOnce() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let opener = try makeOpener(in: folder)
        let status = try runScript(
            pid: String(ProcessInfo.processInfo.processIdentifier),
            app: folder.appendingPathComponent("Gesto.app").path,
            open: opener.path,
            limit: "0"
        )
        #expect(status == 1)
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path))
    }

    @Test("An app path with spaces and a quote reaches the tool unchanged")
    func quotesThePath() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let opener = try makeOpener(in: folder)
        let app = folder.appendingPathComponent("My App's $HOME.app").path
        let status = try runScript(pid: String(try endedProcessIdentifier()), app: app, open: opener.path)
        #expect(status == 0)
        #expect(try String(contentsOf: folder.appendingPathComponent("opened"), encoding: .utf8) == app)
    }

    @Test("A tool that does not exist opens nothing and fails")
    func missingToolFails() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let status = try runScript(
            pid: String(try endedProcessIdentifier()),
            app: folder.appendingPathComponent("Gesto.app").path,
            open: folder.appendingPathComponent("missing").path
        )
        #expect(status != 0)
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("opened").path))
    }

    @Test("The arguments default to /usr/bin/open and a 10 second wait")
    func argumentDefaults() {
        let arguments = AppRelaunch.Arguments(processIdentifier: 1, appURL: URL(fileURLWithPath: "/Applications/Gesto.app"))
        #expect(arguments.openTool.path == "/usr/bin/open")
        #expect(arguments.maximumWaitTenths == 100)
    }
}
