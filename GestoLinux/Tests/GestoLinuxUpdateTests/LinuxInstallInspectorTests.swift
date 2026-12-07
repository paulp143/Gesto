#if os(Linux)
import Foundation
import GestoCore
import GestoLinuxKit
import Testing
@testable import GestoLinuxUpdate

@Suite("LinuxInstallInspector")
struct LinuxInstallInspectorTests {
    /// A fresh directory standing in for the home of the user; removed by the caller.
    private func makeHome() throws -> String {
        let template = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-inspector-XXXXXX").path
        var buffer = Array(template.utf8CString)
        let created = try #require(mkdtemp(&buffer))
        let resolved = try #require(realpath(created, nil))
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private func install(in home: String, key: Bool, version: String?) throws -> String {
        let prefix = home + "/.local/opt/gesto"
        try FileManager.default.createDirectory(atPath: prefix + "/bin", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: prefix + "/share/gesto", withIntermediateDirectories: true)
        if key {
            try Data("key".utf8).write(to: URL(fileURLWithPath: prefix + "/share/gesto/update-key.gpg"))
            try Data("4C6D8C4A10612BA445224B2F44144A822AB33D4D\n".utf8)
                .write(to: URL(fileURLWithPath: prefix + "/share/gesto/update-key.fingerprint"))
        }
        if let version { try Data(version.utf8).write(to: URL(fileURLWithPath: prefix + "/share/gesto/version")) }
        return prefix + "/bin/gesto-update"
    }

    @Test func aTempHomePrefixWithoutKeyIsNotReleaseSigned() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let executable = try install(in: home, key: false, version: "0.1.0\n")
        let inspector = LinuxInstallInspector(executablePath: executable, environment: ["HOME": home])
        #expect(inspector.prefix == home + "/.local/opt/gesto")
        #expect(!inspector.isDebianPackage)
        #expect(inspector.blocker() == .notReleaseSigned)
    }

    @Test func aHomeInstallWithKeyAndVersionCanReplaceItself() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let executable = try install(in: home, key: true, version: "0.1.0\n")
        let inspector = LinuxInstallInspector(executablePath: executable, environment: ["HOME": home])
        #expect(inspector.blocker() == nil)
    }

    @Test func aBadVersionFileIsNotReleaseSigned() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let executable = try install(in: home, key: true, version: "v0.1.0")
        let inspector = LinuxInstallInspector(executablePath: executable, environment: ["HOME": home])
        #expect(inspector.blocker() == .notReleaseSigned)
    }

    @Test func aUsrPrefixIsSystemManagedAndDebian() {
        let inspector = LinuxInstallInspector(executablePath: "/usr/bin/gesto-update", environment: ["HOME": "/home/nobody"])
        #expect(inspector.prefix == "/usr")
        #expect(inspector.isDebianPackage)
        #expect(inspector.blocker() == .systemManaged)
    }

    @Test func aSymlinkedPrefixIsNotWritable() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let executable = try install(in: home, key: true, version: "0.1.0")
        let real = home + "/.local/opt/gesto"
        let link = home + "/.local/opt/link"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: real)
        let inspector = LinuxInstallInspector(
            executablePath: link + "/bin/gesto-update", environment: ["HOME": home]
        )
        #expect(executable.hasPrefix(real))
        #expect(inspector.blocker() == .folderNotWritable)
    }

    @Test func aPrefixWithOtherFilesIsNotDedicated() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let executable = try install(in: home, key: true, version: "0.1.0")
        try Data("mine".utf8).write(to: URL(fileURLWithPath: home + "/.local/opt/gesto/notes.txt"))
        let inspector = LinuxInstallInspector(executablePath: executable, environment: ["HOME": home])
        #expect(inspector.blocker() == .notDedicatedFolder)
    }

    @Test func aParentWritableForOthersIsNotWritable() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let executable = try install(in: home, key: true, version: "0.1.0")
        let parent = home + "/.local/opt"
        try #require(chmod(parent, 0o757) == 0)
        defer { chmod(parent, 0o755) }
        let inspector = LinuxInstallInspector(executablePath: executable, environment: ["HOME": home])
        #expect(inspector.blocker() == .folderNotWritable)
    }

    @Test func aPrefixWithoutBinFolderIsNotWritable() {
        let inspector = LinuxInstallInspector(executablePath: "/tmp/gesto-update", environment: ["HOME": "/tmp"])
        #expect(inspector.prefix == nil)
        #expect(!inspector.isDebianPackage)
        #expect(inspector.blocker() == .folderNotWritable)
    }


    @Test func aKeyWithoutItsFingerprintIsNotReleaseSigned() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let executable = try install(in: home, key: true, version: "0.1.0")
        try FileManager.default.removeItem(atPath: home + "/.local/opt/gesto/share/gesto/update-key.fingerprint")
        let inspector = LinuxInstallInspector(executablePath: executable, environment: ["HOME": home])
        #expect(inspector.blocker() == .notReleaseSigned)
    }
}
#endif
