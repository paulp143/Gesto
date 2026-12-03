import Foundation // URL only; available on Linux via swift-corelibs-foundation.

/// The platform whose update package is chosen from a release (issue #204).
public enum UpdatePlatform: Equatable, Sendable {
    case macOS
    case linux
}

/// What has to be downloaded to install a release on one platform: the archive and, where the platform
/// verifies a detached signature, the signature (downloaded first, because it is small).
public struct UpdatePackage: Equatable, Sendable {
    public let archive: ReleaseAsset
    public let archiveFileName: String
    /// nil on macOS: the code signature sits inside the app.
    public let signature: ReleaseAsset?
    public let signatureFileName: String?

    public init(
        archive: ReleaseAsset,
        archiveFileName: String,
        signature: ReleaseAsset? = nil,
        signatureFileName: String? = nil
    ) {
        self.archive = archive
        self.archiveFileName = archiveFileName
        self.signature = signature
        self.signatureFileName = signatureFileName
    }
}

/// The files of a finished download inside the work directory.
public struct DownloadedUpdate: Equatable, Sendable {
    public let archive: URL
    /// nil on macOS.
    public let signature: URL?

    public init(archive: URL, signature: URL? = nil) {
        self.archive = archive
        self.signature = signature
    }
}

extension ReleaseInfo {
    /// macOS: the zip alone. Linux: the tarball and its signature; if either is missing there is no package,
    /// because an archive without a signature must never be installed.
    public func updatePackage(for platform: UpdatePlatform) -> UpdatePackage? {
        switch platform {
        case .macOS:
            guard let installArchive else { return nil }
            return UpdatePackage(archive: installArchive, archiveFileName: ReleaseFeed.installArchiveName(for: version))
        case .linux:
            guard let linuxArchive, let linuxSignature else { return nil }
            return UpdatePackage(
                archive: linuxArchive,
                archiveFileName: ReleaseFeed.linuxArchiveName(for: version),
                signature: linuxSignature,
                signatureFileName: ReleaseFeed.linuxSignatureName(for: version)
            )
        }
    }
}
