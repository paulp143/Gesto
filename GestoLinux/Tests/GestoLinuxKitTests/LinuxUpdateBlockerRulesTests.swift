import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("LinuxUpdateBlockerRules")
struct LinuxUpdateBlockerRulesTests {
    private func facts(
        prefix: String = "/home/u/.local/opt/gesto",
        home: String? = "/home/u",
        owned: Bool = true,
        key: Bool = true,
        version: Bool = true,
        readOnly: Bool = false,
        replaceable: Bool = true,
        dedicated: Bool = true
    ) -> LinuxInstallFacts {
        LinuxInstallFacts(
            prefix: prefix, home: home, prefixIsOwnedRealDirectory: owned, hasUpdateKey: key,
            hasValidVersionFile: version, isOnReadOnlyFileSystem: readOnly, canReplacePrefix: replaceable,
            hasOnlyGestoEntries: dedicated
        )
    }

    @Test func blockerOrder() {
        #expect(LinuxUpdateBlockerRules.blocker(facts(prefix: "/usr", key: false)) == .systemManaged)
        #expect(LinuxUpdateBlockerRules.blocker(facts(prefix: "/opt/gesto")) == .systemManaged)
        #expect(LinuxUpdateBlockerRules.blocker(facts(home: nil)) == .systemManaged)
        #expect(LinuxUpdateBlockerRules.blocker(facts(key: false)) == .notReleaseSigned)
        #expect(LinuxUpdateBlockerRules.blocker(facts(version: false)) == .notReleaseSigned)
        #expect(LinuxUpdateBlockerRules.blocker(facts(key: false, readOnly: true)) == .notReleaseSigned)
        #expect(LinuxUpdateBlockerRules.blocker(facts(readOnly: true, replaceable: false)) == .readOnlyVolume)
        #expect(LinuxUpdateBlockerRules.blocker(facts(replaceable: false)) == .folderNotWritable)
        #expect(LinuxUpdateBlockerRules.blocker(facts(owned: false)) == .folderNotWritable)
        #expect(LinuxUpdateBlockerRules.blocker(facts(dedicated: false)) == .notDedicatedFolder)
        #expect(LinuxUpdateBlockerRules.blocker(facts(replaceable: false, dedicated: false)) == .folderNotWritable)
        #expect(LinuxUpdateBlockerRules.blocker(facts()) == nil)
    }

    @Test func aDedicatedFolderIsNamedGestoAndHoldsOnlyBinAndShare() {
        #expect(LinuxUpdateBlockerRules.isDedicatedFolder(prefix: "/home/u/.local/opt/gesto", entries: ["bin", "share"]))
        #expect(LinuxUpdateBlockerRules.isDedicatedFolder(prefix: "/home/u/.local/opt/gesto", entries: []))
        #expect(!LinuxUpdateBlockerRules.isDedicatedFolder(prefix: "/home/u/.local/opt/gesto", entries: ["bin", "share", "lib"]))
        #expect(!LinuxUpdateBlockerRules.isDedicatedFolder(prefix: "/home/u/.local", entries: ["bin", "share", "opt"]))
        #expect(!LinuxUpdateBlockerRules.isDedicatedFolder(prefix: "/home/u/.local/opt/gesto-2", entries: ["bin", "share"]))
        #expect(!LinuxUpdateBlockerRules.isDedicatedFolder(prefix: "/home/u/.local/opt/gesto", entries: nil))
    }

    @Test func homeItselfIsNotInsideHome() {
        #expect(!LinuxUpdateBlockerRules.isInsideHome("/home/u", home: "/home/u"))
        #expect(!LinuxUpdateBlockerRules.isInsideHome("/home/uvw/gesto", home: "/home/u"))
        #expect(LinuxUpdateBlockerRules.isInsideHome("/home/u/gesto", home: "/home/u"))
        #expect(!LinuxUpdateBlockerRules.isInsideHome("/usr", home: "/"))
        #expect(!LinuxUpdateBlockerRules.isInsideHome("/usr", home: nil))
    }

    @Test func usrIsTheDebianPackage() {
        #expect(LinuxUpdateBlockerRules.isDebianPackage(prefix: "/usr"))
        #expect(!LinuxUpdateBlockerRules.isDebianPackage(prefix: "/usr/local"))
        #expect(!LinuxUpdateBlockerRules.isDebianPackage(prefix: "/home/u/.local/opt/gesto"))
    }
}
