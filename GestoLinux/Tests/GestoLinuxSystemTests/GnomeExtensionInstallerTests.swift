#if os(Linux)
import Foundation
import Glibc
import GestoLinuxKit
import Testing
@testable import GestoLinuxSystem

/// A home and an installation of Gesto in one temporary folder.
private struct Folders {
    let root: URL
    let source: URL
    let extensions: URL
    let target: URL
    let installer: GnomeExtensionInstaller

    init() throws {
        var template = Array("/tmp/gesto-extension-XXXXXX".utf8CString)
        root = URL(fileURLWithPath: String(cString: try #require(mkdtemp(&template))))
        source = root.appendingPathComponent("share/gesto/gnome-extension")
        extensions = root.appendingPathComponent("home/.local/share/gnome-shell/extensions")
        target = extensions.appendingPathComponent("gesto@paulp143.github.io")
        installer = GnomeExtensionInstaller(source: source.path, target: target.path)
        try write("lib/connection.js", "one", in: source)
        try write("metadata.json", #"{"version-name": "1.0.0"}"#, in: source)
    }

    func write(_ path: String, _ text: String, in folder: URL) throws {
        let file = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func text(_ path: String) -> String? {
        try? String(contentsOf: target.appendingPathComponent(path), encoding: .utf8)
    }

    /// Everything in the extensions folder, so that leftovers of a copy would show.
    var extensionNames: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: extensions.path)) ?? []).sorted()
    }

    func mode(_ path: String) -> mode_t {
        var info = stat()
        _ = lstat(target.appendingPathComponent(path).path, &info)
        return info.st_mode & 0o777
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

/// Copying the GNOME Shell extension into the home folder. Only temporary folders are used.
@Suite("GNOME extension installer")
struct GnomeExtensionInstallerTests {
    @Test func installingCopiesTheExtensionReadableForTheShell() throws {
        let folders = try Folders()
        defer { folders.remove() }
        #expect(!folders.installer.isInstalled)
        #expect(folders.installer.installedVersion() == nil)
        try folders.installer.install()
        #expect(folders.installer.isInstalled)
        #expect(folders.installer.installedVersion() == "1.0.0")
        #expect(folders.text("lib/connection.js") == "one")
        #expect(folders.mode("") == 0o755)
        #expect(folders.mode("lib") == 0o755)
        #expect(folders.mode("lib/connection.js") == 0o644)
        #expect(folders.extensionNames == ["gesto@paulp143.github.io"])
    }

    @Test func installingAgainExchangesTheWholeCopyAndLeavesOtherExtensions() throws {
        let folders = try Folders()
        defer { folders.remove() }
        try folders.write("other@example.org/metadata.json", "{}", in: folders.extensions)
        try folders.installer.install()
        try folders.write("stale.js", "old", in: folders.target)
        try folders.write("lib/connection.js", "two", in: folders.source)
        try folders.installer.install()
        #expect(folders.text("lib/connection.js") == "two")
        #expect(folders.text("stale.js") == nil)
        #expect(folders.extensionNames == ["gesto@paulp143.github.io", "other@example.org"])
    }

    /// A link in the source stops the copy halfway, like any other failure would.
    @Test func anAbortedCopyKeepsTheOldOne() throws {
        let folders = try Folders()
        defer { folders.remove() }
        try folders.installer.install()
        try folders.write("lib/connection.js", "two", in: folders.source)
        try FileManager.default.createSymbolicLink(
            atPath: folders.source.appendingPathComponent("zz.js").path, withDestinationPath: "/etc/hostname"
        )
        #expect(throws: GnomeExtensionInstaller.Failure.self) { try folders.installer.install() }
        #expect(folders.text("lib/connection.js") == "one")
        #expect(folders.extensionNames == ["gesto@paulp143.github.io"])
    }

    @Test func aLinkInThePlaceOfTheCopyIsNeitherFollowedNorRemoved() throws {
        let folders = try Folders()
        defer { folders.remove() }
        let elsewhere = folders.root.appendingPathComponent("checkout")
        try folders.write("metadata.json", #"{"version-name": "9.9.9"}"#, in: elsewhere)
        try FileManager.default.createDirectory(at: folders.extensions, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: folders.target.path, withDestinationPath: elsewhere.path)
        #expect(!folders.installer.isInstalled)
        #expect(folders.installer.installedVersion() == nil)
        #expect(throws: GnomeExtensionInstaller.Failure.self) { try folders.installer.install() }
        #expect(throws: GnomeExtensionInstaller.Failure.self) { try folders.installer.remove() }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: folders.target.path) == elsewhere.path)
        #expect(try FileManager.default.contentsOfDirectory(atPath: elsewhere.path) == ["metadata.json"])
    }

    @Test(arguments: ["gnome-shell", "gnome-shell/extensions"])
    func aLinkedShellFolderIsNotFollowed(folder: String) throws {
        let folders = try Folders()
        defer { folders.remove() }
        let elsewhere = folders.root.appendingPathComponent("elsewhere")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        let link = folders.root.appendingPathComponent("home/.local/share/" + folder)
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: elsewhere.path)
        #expect(throws: GnomeExtensionInstaller.Failure.self) { try folders.installer.install() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: elsewhere.path).isEmpty)
    }

    /// Tests run as root in the container, so a file in the way stands in for a folder that cannot be written.
    @Test func aFolderThatCannotBeWrittenFails() throws {
        let folders = try Folders()
        defer { folders.remove() }
        try folders.write("extensions", "a file", in: folders.extensions.deletingLastPathComponent())
        #expect(throws: (any Error).self) { try folders.installer.install() }
    }

    @Test func installingWithoutTheSourceOrAHomeFails() throws {
        let folders = try Folders()
        defer { folders.remove() }
        #expect(throws: GnomeExtensionInstaller.Failure.self) {
            try GnomeExtensionInstaller(source: folders.root.path + "/none", target: folders.target.path).install()
        }
        #expect(throws: GnomeExtensionInstaller.Failure.self) {
            try GnomeExtensionInstaller(source: folders.source.path, target: nil).install()
        }
        #expect(folders.extensionNames.isEmpty)
    }

    @Test func removingDeletesOnlyTheCopy() throws {
        let folders = try Folders()
        defer { folders.remove() }
        try folders.installer.remove()
        try folders.write("other@example.org/metadata.json", "{}", in: folders.extensions)
        try folders.installer.install()
        try folders.installer.remove()
        #expect(folders.extensionNames == ["other@example.org"])
    }

    @Test func onlyAnOutdatedCopyIsRenewed() throws {
        let folders = try Folders()
        defer { folders.remove() }
        #expect(try !folders.installer.renewIfOutdated())
        #expect(folders.extensionNames.isEmpty)
        try folders.installer.install()
        #expect(try !folders.installer.renewIfOutdated())
        try folders.write("metadata.json", #"{"version-name": "1.1.0"}"#, in: folders.source)
        #expect(try folders.installer.renewIfOutdated())
        #expect(folders.installer.installedVersion() == "1.1.0")
    }

    @Test func theTargetIsTheUsersExtensionFolder() {
        #expect(LinuxPaths.gnomeExtensionDirectory(environment: ["HOME": "/home/x"])
            == "/home/x/.local/share/gnome-shell/extensions/gesto@paulp143.github.io")
        #expect(LinuxPaths.gnomeExtensionDirectory(environment: ["HOME": "/home/x", "XDG_DATA_HOME": "/data"])
            == "/data/gnome-shell/extensions/gesto@paulp143.github.io")
        #expect(LinuxPaths.gnomeExtensionDirectory(environment: ["XDG_DATA_HOME": "relative"]) == nil)
    }
}
#endif
