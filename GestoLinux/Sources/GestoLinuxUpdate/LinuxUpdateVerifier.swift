#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit

/// The command-line tools the Linux update verification runs, by absolute path (issue #206). The defaults are the
/// system tools; tests point them elsewhere.
public struct LinuxUpdateTools: Sendable, Equatable {
    public let gpgv: String
    public let gzip: String
    public let tar: String
    public let timeout: String

    public init(gpgv: String, gzip: String, tar: String, timeout: String) {
        self.gpgv = gpgv
        self.gzip = gzip
        self.tar = tar
        self.timeout = timeout
    }

    public static let system = LinuxUpdateTools(
        gpgv: "/usr/bin/gpgv", gzip: "/usr/bin/gzip", tar: "/usr/bin/tar", timeout: "/usr/bin/timeout"
    )
}

/// Checks a downloaded Linux update before anything is replaced (issue #206), in this order:
///  1. the detached signature, with `gpgv` against the key that ships in the install (`keyringPath`), made by the
///     key whose fingerprint the install pins (`fingerprintPath`),
///  2. the tar listing, read by Gesto's own ustar reader, against the release layout,
///  3. the unpacking with `tar`, then a walk that finds only regular files and folders and executable binaries,
///  4. the version in `share/gesto/version`.
/// Nothing is unpacked before the signature and the listing are good. Every external tool runs under `timeout`
/// with a fixed environment, and the user's own GnuPG home is never read or written (`--homedir` is a private folder).
public struct LinuxUpdateVerifier: UpdateVerifier {
    static let environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin"]

    private let keyringPath: String
    private let fingerprintPath: String
    private let tools: LinuxUpdateTools

    public init(keyringPath: String, fingerprintPath: String, tools: LinuxUpdateTools = .system) {
        self.keyringPath = keyringPath
        self.fingerprintPath = fingerprintPath
        self.tools = tools
    }

    public func verify(
        _ download: DownloadedUpdate,
        in workDirectory: URL,
        expectedVersion: ReleaseVersion,
        currentVersion: ReleaseVersion
    ) async throws -> VerifiedUpdate {
        let files = FileManager.default
        guard let signature = download.signature, Self.isRegularFile(keyringPath), Self.isRegularFile(signature.path),
              let pinned = pinnedFingerprint() else {
            throw UpdateInstallFailure.signatureInvalid
        }

        // 1. Signature.
        let gnupgHome = workDirectory.appendingPathComponent("gnupg")
        let statusFile = workDirectory.appendingPathComponent("gpgv-status")
        try Self.makePrivateDirectory(gnupgHome)
        let gpgvStatus = try await run(
            tools.gpgv,
            ["--homedir", gnupgHome.path, "--keyring", keyringPath, "--status-fd", "1", "--", signature.path, download.archive.path],
            seconds: 60, output: statusFile, failure: .signatureInvalid
        )
        let statusText = (try? String(contentsOf: statusFile, encoding: .utf8)) ?? ""
        // A key in the keyring that the install does not pin is not enough: the signer must be the pinned key.
        guard let signer = GpgvStatus.signerFingerprint(statusOutput: statusText, exitStatus: gpgvStatus),
              signer == pinned else {
            throw UpdateInstallFailure.signatureInvalid
        }
        try Task.checkCancellation()

        // 2. Listing.
        let tarFile = workDirectory.appendingPathComponent("update.tar")
        guard try await run(tools.gzip, ["-dc", "--", download.archive.path], seconds: 120, output: tarFile) == 0 else {
            throw UpdateInstallFailure.invalidArchive
        }
        try Task.checkCancellation()
        let entries = try Self.readEntries(tarPath: tarFile.path)
        guard LinuxUpdateLayout.validate(entries, version: expectedVersion.description) else {
            throw UpdateInstallFailure.invalidArchive
        }
        try Task.checkCancellation()

        // 3. Unpacking.
        let unpacked = workDirectory.appendingPathComponent("unpacked")
        try Self.makePrivateDirectory(unpacked)
        let tarStatus = try await run(
            tools.tar,
            ["-x", "-f", tarFile.path, "-C", unpacked.path, "--no-same-owner", "--no-same-permissions"],
            seconds: 120, output: nil
        )
        guard tarStatus == 0 else { throw UpdateInstallFailure.invalidArchive }
        try Task.checkCancellation()
        let root = unpacked.appendingPathComponent(LinuxUpdateLayout.topFolderName(version: expectedVersion.description))
        try Self.checkUnpackedTree(unpacked: unpacked, root: root, listed: entries)

        // 4. Version.
        let versionText = try? String(contentsOf: root.appendingPathComponent("share/gesto/version"), encoding: .utf8)
        guard let version = LinuxPaths.releaseVersion(fileText: versionText),
              version == expectedVersion, version > currentVersion else {
            throw UpdateInstallFailure.versionMismatch
        }

        for name in [download.archive.path, signature.path, tarFile.path, statusFile.path] {
            try? files.removeItem(atPath: name)
        }
        return VerifiedUpdate(appURL: root, version: expectedVersion)
    }

    // MARK: Listing

    /// Reads the entries of an uncompressed tar file block by block and skips the data with a seek, so the content
    /// is never read into memory. Throws `.invalidArchive` for an invalid header, a short block, data that ends
    /// beyond the file, more than `LinuxUpdateLayout.maximumEntries` entries, or a file without an end marker.
    static func readEntries(tarPath: String) throws -> [UstarEntry] {
        guard let handle = FileHandle(forReadingAtPath: tarPath) else { throw UpdateInstallFailure.invalidArchive }
        defer { try? handle.close() }
        let fileSize: UInt64
        do { fileSize = try handle.seekToEnd() } catch { throw UpdateInstallFailure.invalidArchive }
        var offset: UInt64 = 0
        var entries: [UstarEntry] = []
        while true {
            let block: Data?
            do {
                try handle.seek(toOffset: offset)
                block = try handle.read(upToCount: UstarHeader.blockSize)
            } catch {
                throw UpdateInstallFailure.invalidArchive
            }
            guard let block, block.count == UstarHeader.blockSize else { throw UpdateInstallFailure.invalidArchive }
            offset += UInt64(UstarHeader.blockSize)
            switch UstarHeader.parse(Array(block)) {
            case .endOfArchive:
                return entries
            case .invalid:
                throw UpdateInstallFailure.invalidArchive
            case .entry(let entry):
                entries.append(entry)
                guard entries.count <= LinuxUpdateLayout.maximumEntries else { throw UpdateInstallFailure.invalidArchive }
                offset += UInt64(UstarHeader.dataBlocks(forSize: entry.size)) * UInt64(UstarHeader.blockSize)
                guard offset <= fileSize else { throw UpdateInstallFailure.invalidArchive }
            }
        }
    }

    // MARK: Unpacked tree

    /// Only regular files and folders, and nothing that the listing did not name (tar may create a folder without an
    /// entry of its own, so the folders of every listed path count as named). The required files are regular files,
    /// and the binaries are regular and executable by the owner.
    private static func checkUnpackedTree(unpacked: URL, root: URL, listed: [UstarEntry]) throws {
        let files = FileManager.default
        var named = Set<String>()
        for entry in listed {
            var path = entry.path
            named.insert(path)
            while let slash = path.lastIndex(of: "/") {
                path = String(path[..<slash])
                named.insert(path)
            }
        }
        guard let enumerator = files.enumerator(atPath: unpacked.path) else { throw UpdateInstallFailure.invalidArchive }
        for case let relative as String in enumerator {
            guard named.contains(relative) else { throw UpdateInstallFailure.invalidArchive }
            let type = try? files.attributesOfItem(atPath: unpacked.appendingPathComponent(relative).path)[.type] as? FileAttributeType
            guard type == .typeRegular || type == .typeDirectory else { throw UpdateInstallFailure.invalidArchive }
        }
        for name in LinuxUpdateLayout.requiredFiles {
            var info = stat()
            guard lstat(root.appendingPathComponent(name).path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
                throw UpdateInstallFailure.invalidArchive
            }
        }
        for name in LinuxUpdateLayout.executables {
            var info = stat()
            guard lstat(root.appendingPathComponent(name).path, &info) == 0,
                  (info.st_mode & S_IFMT) == S_IFREG, info.st_mode & S_IXUSR != 0 else {
                throw UpdateInstallFailure.invalidArchive
            }
        }
    }

    // MARK: Helpers

    /// `timeout --kill-after=5 <seconds> <tool> <arguments>` with the fixed environment.
    private func run(
        _ tool: String, _ arguments: [String], seconds: Int, output: URL?, failure: UpdateInstallFailure = .invalidArchive
    ) async throws -> Int32 {
        do {
            return try await LinuxProcessRunner.run(
                tools.timeout,
                arguments: ["--kill-after=5", String(seconds), tool] + arguments,
                environment: Self.environment,
                standardOutput: output
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // A tool that cannot be started is a failure of the check, never a pass.
            throw failure
        }
    }

    /// The fingerprint the install pins, or `nil` if the file is missing or does not hold one fingerprint.
    private func pinnedFingerprint() -> String? {
        guard Self.isRegularFile(fingerprintPath),
              let text = try? String(contentsOfFile: fingerprintPath, encoding: .utf8) else { return nil }
        let fingerprint = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return GpgvStatus.isFingerprint(fingerprint) ? fingerprint : nil
    }

    private static func isRegularFile(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeRegular
    }

    private static func makePrivateDirectory(_ url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        } catch {
            throw UpdateInstallFailure.storageFailed
        }
    }
}
#endif
