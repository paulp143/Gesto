import Foundation
import Testing
@testable import GestoLinuxKit

/// `install-local.sh` writes the settings launcher in the shell; `DesktopEntry.settingsLauncher` is the
/// tested reference for the Desktop Entry quoting rules. Both must produce the same text (issue #172).
@Suite("Install script launcher")
struct InstallScriptLauncherTests {
    static let script = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("scripts/install-local.sh")

    static func printLauncher(_ path: String) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path, "--print-launcher", path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    @Test(arguments: [
        "/home/u/.local/opt/gesto/bin/gesto-settings",
        "/opt/with space/bin/gesto-settings",
        "/opt/quote\"d/gesto-settings",
        "/opt/dollar$home/gesto-settings",
        "/opt/back`tick/gesto-settings",
        "/opt/back\\slash/gesto-settings",
        "/opt/percent%s/gesto-settings",
    ])
    func scriptMatchesTheSwiftReference(path: String) throws {
        let result = try Self.printLauncher(path)
        #expect(result.status == 0)
        #expect(result.output == DesktopEntry.settingsLauncher(executablePath: path))
    }

    @Test func relativePathIsRefused() throws {
        #expect(FileManager.default.fileExists(atPath: Self.script.path), "the script moved: \(Self.script.path)")
        #expect(try Self.printLauncher("relative/gesto-settings").status == 64)
    }
}
