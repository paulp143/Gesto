import Foundation
import Testing
@testable import GestoCore

@Suite("UpdatePackage")
struct UpdatePackageTests {
    private let version = ReleaseVersion(major: 0, minor: 3, patch: 0)!
    private let url = URL(string: "https://github.com/paulp143/Gesto/releases/tag/v0.3.0")!
    private let zip = ReleaseAsset(id: 1, size: 100)
    private let tar = ReleaseAsset(id: 2, size: 200)
    private let sig = ReleaseAsset(id: 3, size: 50)

    @Test("macOS takes the zip without a signature")
    func macOS() {
        let release = ReleaseInfo(version: version, pageURL: url, installArchive: zip, linuxArchive: tar, linuxSignature: sig)
        let package = release.updatePackage(for: .macOS)
        #expect(package == UpdatePackage(archive: zip, archiveFileName: "Gesto-0.3.0.zip"))
        #expect(package?.signature == nil)
    }

    @Test("Linux takes the tarball with its signature")
    func linux() {
        let release = ReleaseInfo(version: version, pageURL: url, installArchive: zip, linuxArchive: tar, linuxSignature: sig)
        #expect(release.updatePackage(for: .linux) == UpdatePackage(
            archive: tar, archiveFileName: "gesto-0.3.0-linux-amd64.tar.gz",
            signature: sig, signatureFileName: "gesto-0.3.0-linux-amd64.tar.gz.sig"
        ))
    }

    @Test("Linux needs both assets")
    func linuxIncomplete() {
        #expect(ReleaseInfo(version: version, pageURL: url, linuxArchive: tar).updatePackage(for: .linux) == nil)
        #expect(ReleaseInfo(version: version, pageURL: url, linuxSignature: sig).updatePackage(for: .linux) == nil)
        #expect(ReleaseInfo(version: version, pageURL: url, installArchive: zip).updatePackage(for: .linux) == nil)
    }

    @Test("macOS needs the zip")
    func macOSIncomplete() {
        #expect(ReleaseInfo(version: version, pageURL: url, linuxArchive: tar, linuxSignature: sig).updatePackage(for: .macOS) == nil)
    }
}
