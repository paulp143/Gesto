import Foundation
import Testing
@testable import GestoLinuxKit

/// The rule in `setup-permissions.sh` and `LinuxAccessSetup.expectedRule` must stay identical (issue #171).
@Suite("Setup script rule")
struct SetupScriptRuleTests {
    @Test func ruleMatchesSetupScript() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/setup-permissions.sh")
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
        let start = try #require(lines.firstIndex { $0.contains("<<'EOF'") })
        let end = try #require(lines[(start + 1)...].firstIndex { $0 == "EOF" })
        let rule = lines[(start + 1)..<end].joined(separator: "\n") + "\n"
        #expect(rule == LinuxAccessSetup.expectedRule)
    }
}
