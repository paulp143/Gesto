import Foundation
import GestoCore
import Security

/// Checks a downloaded update archive before anything is replaced (issue #194). The archive is unpacked into a
/// folder inside the work directory, must hold exactly one `Gesto.app` without symbolic links, and the app must
/// satisfy the designated requirement of the running app (same bundle identifier, same release certificate).
/// Only then its version is read, because the Info.plist is part of what the signature seals.
///
/// The checks run in a nonisolated async method, so they do not occupy the main actor (Swift 6.0 without
/// `NonisolatedNonsendingByDefault`). A zip bomb is not defended against: it would need a compromised release,
/// and the work directory is removed after any failure.
struct UpdateArchiveVerifier: UpdateVerifier {
    static let appName = "Gesto.app"
    /// The folder inside the work directory that the archive is unpacked into.
    static let extractedFolderName = "extracted"

    private let requirementText: @Sendable () -> String?
    private let ditto: URL

    /// `requirementText` is `RunningAppSigning.releaseRequirementText` in the app; tests pass fixed texts.
    init(requirementText: @escaping @Sendable () -> String?, ditto: URL = URL(fileURLWithPath: "/usr/bin/ditto")) {
        self.requirementText = requirementText
        self.ditto = ditto
    }

    func verify(
        _ download: DownloadedUpdate,
        in workDirectory: URL,
        expectedVersion: ReleaseVersion,
        currentVersion: ReleaseVersion
    ) async throws -> VerifiedUpdate {
        let target = workDirectory.appendingPathComponent(Self.extractedFolderName)
        let status: Int32
        do {
            status = try await ProcessRunner.run(ditto, arguments: ["-x", "-k", download.archive.path, target.path])
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw UpdateInstallFailure.invalidArchive
        }
        guard status == 0 else { throw UpdateInstallFailure.invalidArchive }

        let app = try Self.singleApp(in: target)
        guard let requirement = requirementText(), Self.isSignatureValid(appURL: app, requirementText: requirement) else {
            throw UpdateInstallFailure.signatureInvalid
        }
        guard let version = Self.bundleVersion(of: app), version == expectedVersion, version > currentVersion else {
            throw UpdateInstallFailure.versionMismatch
        }
        return VerifiedUpdate(appURL: app, version: version)
    }

    /// The app in `directory`, which must hold exactly `Gesto.app` (hidden entries count) as a real directory,
    /// with no symbolic link anywhere inside. Every link is refused, even one that stays inside the app: a
    /// release build has none, and a link is the way out of the unpacked folder.
    static func singleApp(in directory: URL) throws -> URL {
        let fileManager = FileManager.default
        guard let entries = try? fileManager.contentsOfDirectory(atPath: directory.path), entries == [appName] else {
            throw UpdateInstallFailure.invalidArchive
        }
        let app = directory.appendingPathComponent(appName)
        // `attributesOfItem` does not follow a link, so a link named Gesto.app is not a directory here.
        guard (try? fileManager.attributesOfItem(atPath: app.path))?[.type] as? FileAttributeType == .typeDirectory,
              let subpaths = try? fileManager.subpathsOfDirectory(atPath: app.path)
        else { throw UpdateInstallFailure.invalidArchive }
        for subpath in subpaths {
            let attributes = try? fileManager.attributesOfItem(atPath: app.appendingPathComponent(subpath).path)
            guard let type = attributes?[.type] as? FileAttributeType, type != .typeSymbolicLink else {
                throw UpdateInstallFailure.invalidArchive
            }
        }
        return app
    }

    /// True if the app satisfies `requirementText`, checked for every architecture, strictly, including nested
    /// code. An unreadable requirement or an unsigned app is false.
    static func isSignatureValid(appURL: URL, requirementText: String) -> Bool {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(requirementText as CFString, [], &requirement) == errSecSuccess,
              let requirement
        else { return false }
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(appURL as CFURL, [], &staticCode) == errSecSuccess, let staticCode
        else { return false }
        let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures) | UInt32(kSecCSStrictValidate) | UInt32(kSecCSCheckNestedCode))
        return SecStaticCodeCheckValidity(staticCode, flags, requirement) == errSecSuccess
    }

    /// `CFBundleShortVersionString` of the app, if it is a valid release version.
    static func bundleVersion(of appURL: URL) -> ReleaseVersion? {
        let plist = appURL.appendingPathComponent("Contents/Info.plist")
        guard let dictionary = NSDictionary(contentsOf: plist),
              let text = dictionary["CFBundleShortVersionString"] as? String
        else { return nil }
        return ReleaseVersion(text)
    }
}
