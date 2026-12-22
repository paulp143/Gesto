import GestoAgentProtocol
import Testing
@testable import GestoLinuxKit

@Suite("Shell handshake")
struct ShellHandshakeTests {
    private func hello(protocolVersion: Int = 1, role: ShellRole = .main, shellVersion: String = "46.0") -> ShellToDaemon {
        .hello(protocolVersion: protocolVersion, role: role, extensionVersion: "1.4.0", shellVersion: shellVersion)
    }

    @Test(arguments: [ShellRole.main, .probe])
    func shell46IsAccepted(role: ShellRole) {
        #expect(ShellHandshake.evaluate(hello(role: role)) == .accept(role))
    }

    @Test(arguments: [0, 2])
    func anotherProtocolIsRejected(version: Int) {
        #expect(ShellHandshake.evaluate(hello(protocolVersion: version)) == .reject(.protocolVersion(version)))
    }

    @Test(arguments: ["45.9", "47.0", "beta", "", "46x"])
    func anUnsupportedShellIsRejected(version: String) {
        #expect(ShellHandshake.evaluate(hello(shellVersion: version)) == .reject(.shellVersion(version)))
    }

    @Test(arguments: ["46", "46.0", "46.rc"])
    func theMajorNumberDecides(version: String) {
        #expect(ShellHandshake.shellMajor(version) == 46)
    }

    @Test func anythingButAHelloIsInvalid() {
        #expect(ShellHandshake.evaluate(.focusNone) == .invalid)
        #expect(ShellHandshake.evaluate(nil) == .invalid)
    }
}
