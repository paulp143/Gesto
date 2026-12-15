import Foundation
import Testing

@testable import GestoLinuxKit

/// The language restart script (issue #262), run for real with `/bin/sh`. The success case needs `/usr/bin/flock`
/// (util-linux), which macOS does not have; there it is a platform condition, not a skipped check.
@Suite("LanguageRestartScript")
struct LanguageRestartScriptTests {
    private static let hasFlock = FileManager.default.isExecutableFile(atPath: "/usr/bin/flock")

    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-language-restart-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("bin"), withIntermediateDirectories: true)
        return folder
    }

    private func run(lock: String, daemon: String, wait: String) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", LanguageRestartScript.text, "gesto-language-restart", lock, daemon, wait]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    @Test("arguments of the wrong shape are refused with status 2")
    func refusesWrongArguments() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let lock = folder.appendingPathComponent("gesto.lock").path
        let daemon = folder.appendingPathComponent("bin/gesto").path
        #expect(try run(lock: folder.appendingPathComponent("other.lock").path, daemon: daemon, wait: "5") == 2)
        #expect(try run(lock: lock, daemon: folder.appendingPathComponent("bin/other").path, wait: "5") == 2)
        #expect(try run(lock: lock, daemon: daemon, wait: "0") == 2)
        #expect(try run(lock: lock, daemon: daemon, wait: "abc") == 2)
        #expect(try run(lock: lock, daemon: daemon, wait: "1000") == 2)
        #expect(try run(lock: "gesto.lock", daemon: daemon, wait: "5") == 2)
    }

    @Test("with a free lock the daemon is started", .enabled(if: LanguageRestartScriptTests.hasFlock))
    func startsTheDaemon() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let marker = folder.appendingPathComponent("started").path
        let daemon = folder.appendingPathComponent("bin/gesto")
        try "#!/bin/sh\n: > \"\(marker)\"\n".write(to: daemon, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: daemon.path)
        let status = try run(lock: folder.appendingPathComponent("gesto.lock").path, daemon: daemon.path, wait: "5")
        #expect(status == 0)
        #expect(FileManager.default.fileExists(atPath: marker))
    }

    @Test("the limit is 30 seconds and the script checks its arguments first")
    func shape() {
        #expect(LanguageRestartScript.maximumWaitSeconds == 30)
        let lines = LanguageRestartScript.text.split(separator: "\n").map(String.init)
        #expect(lines.firstIndex { $0.hasPrefix("exec 9<>") } == 4)
    }
}
