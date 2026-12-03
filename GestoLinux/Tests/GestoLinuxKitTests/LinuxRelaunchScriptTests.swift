import Testing
@testable import GestoLinuxKit

@Suite("LinuxRelaunchScript")
struct LinuxRelaunchScriptTests {
    @Test("work folder names are the prefix and exactly six alphanumeric characters")
    func workDirectoryNames() {
        #expect(LinuxRelaunchScript.isWorkDirectoryName(".gesto-update-aB3dE9"))
        #expect(LinuxRelaunchScript.isWorkDirectoryName(".gesto-update-000000"))
        for bad in [".gesto-update-", ".gesto-update-12345", ".gesto-update-1234567", ".gesto-update-12 456",
                    ".gesto-update-12_456", ".gesto-update-12.456", "gesto-update-123456", ".gesto-update-12345é",
                    ".gesto-update-../abc", ".gesto-updatex123456", "", "x.gesto-update-123456"] {
            #expect(!LinuxRelaunchScript.isWorkDirectoryName(bad), "\(bad)")
        }
    }

    @Test("the script checks all four arguments before it does anything")
    func scriptRefusesArgumentsOfTheWrongShape() {
        let lines = LinuxRelaunchScript.text.split(separator: "\n").map(String.init)
        let firstAction = lines.firstIndex { $0.hasPrefix("exec 9<>") }
        #expect(firstAction == 6)
        let guards = lines.prefix(6).filter { $0.hasPrefix("case ") }
        #expect(guards.count == 5)
        #expect(LinuxRelaunchScript.text.contains("/*/gesto.lock"))
        #expect(LinuxRelaunchScript.text.contains("/*/bin/gesto"))
        #expect(LinuxRelaunchScript.text.contains("/*/.gesto-update-??????"))
        #expect(LinuxRelaunchScript.text.contains("[1-9]|[1-9][0-9]|[1-9][0-9][0-9]"))
        #expect(LinuxRelaunchScript.text.contains("\"$3\"/*) exit 2"))
        #expect(LinuxRelaunchScript.maximumWaitSeconds == 60)
    }
}
