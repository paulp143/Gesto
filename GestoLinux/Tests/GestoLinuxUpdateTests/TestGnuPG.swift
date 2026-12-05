#if os(Linux)
import Foundation

/// A throw-away GnuPG home for the tests (issue #206): keys are made, exported and used for signing inside a
/// private folder below the temporary directory. The real `~/.gnupg` is never touched: every call passes `--homedir`.
final class TestGnuPG {
    let home: URL
    private let gpg = "/usr/bin/gpg"

    init() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-gnupg-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try run(["--batch", "--passphrase", "", "--quick-gen-key", "test@example.invalid", "ed25519", "sign", "never"])
    }

    /// Binary public keyring, the format `gpgv --keyring` reads.
    func exportPublicKey(to url: URL) throws {
        try run(["--batch", "--export", "--output", url.path])
    }

    /// The fingerprint of the primary key, the form gpgv prints and the fingerprint file of an install holds.
    func primaryFingerprint() throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: gpg)
        process.arguments = ["--homedir", home.path, "--batch", "--with-colons", "--fingerprint", "--list-keys"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, let text = String(data: data, encoding: .utf8),
              let line = text.split(separator: "\n").first(where: { $0.hasPrefix("fpr:") }) else {
            throw CocoaError(.fileReadUnknown)
        }
        // fpr:::::::::<fingerprint>: — the fingerprint is the tenth field.
        let fields = line.split(separator: ":", omittingEmptySubsequences: false)
        guard fields.count > 9 else { throw CocoaError(.fileReadUnknown) }
        return String(fields[9])
    }

    func detachSign(_ file: URL, to signature: URL) throws {
        try run(["--batch", "--yes", "--detach-sign", "--output", signature.path, file.path])
    }

    func cleanUp() {
        let kill = Process()
        kill.executableURL = URL(fileURLWithPath: "/usr/bin/gpgconf")
        kill.arguments = ["--homedir", home.path, "--kill", "all"]
        kill.standardOutput = FileHandle.nullDevice
        kill.standardError = FileHandle.nullDevice
        try? kill.run()
        kill.waitUntilExit()
        try? FileManager.default.removeItem(at: home)
    }

    private func run(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: gpg)
        process.arguments = ["--homedir", home.path] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}
#endif
