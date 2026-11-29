import Foundation
import Testing
@testable import GestoAgentProtocol

@Suite("AgentWireFormat")
struct AgentWireFormatTests {
    static let daemonMessages: [DaemonToAgent] = [
        .hudShow,
        .hudUpdate(arrows: "↑←", label: "Rückgängig"),
        .hudUpdate(arrows: "→", label: ""),
        .hudHide,
        .hudText("Gesten aus", milliseconds: 1500),
        .helpBar(title: "Gesten · firefox", rows: [HelpBarRow(arrows: "←", label: "Zurück"), HelpBarRow(arrows: "↑←", label: "Tab davor")], seconds: 4),
        .helpBar(title: "Gesten", rows: [], seconds: 1),
        .helpBarHide,
        .tray(.running),
        .tray(.paused),
        .tray(.attention("Zugriff fehlt")),
        .problem(title: "Ein Kürzel ging verloren", body: "Zeile 1\nZeile 2\tmit Tab und \\ Backslash"),
    ]

    static let agentMessages: [AgentToDaemon] = [.ready(hud: true), .ready(hud: false), .openSettings, .togglePause, .quit]

    private static func line(_ encoded: String) -> Substring {
        #expect(encoded.hasSuffix("\n"))
        return Substring(encoded.dropLast())
    }

    @Test(arguments: daemonMessages)
    func daemonMessageRoundTrips(message: DaemonToAgent) {
        #expect(AgentWireFormat.decodeDaemonMessage(Self.line(AgentWireFormat.encode(message))) == message)
    }

    @Test(arguments: agentMessages)
    func agentMessageRoundTrips(message: AgentToDaemon) {
        #expect(AgentWireFormat.decodeAgentMessage(Self.line(AgentWireFormat.encode(message))) == message)
    }

    @Test(arguments: daemonMessages)
    func encodedMessageIsExactlyOneLine(message: DaemonToAgent) {
        let encoded = AgentWireFormat.encode(message)
        #expect(encoded.unicodeScalars.filter { $0 == "\n" }.count == 1)
        #expect(encoded.hasSuffix("\n"))
    }

    /// "\r\n" is a single Character in Swift; it must still be escaped, or it would split the line.
    @Test func windowsNewlineInATextFieldCannotSplitTheLine() {
        let message = DaemonToAgent.problem(title: "a\r\nb", body: "c\rd\ne")
        let encoded = AgentWireFormat.encode(message)
        #expect(encoded.unicodeScalars.filter { $0 == "\n" }.count == 1)
        #expect(AgentWireFormat.decodeDaemonMessage(Self.line(encoded)) == message)
    }

    @Test(arguments: ["", "bogus", "hud-show\textra", "hud-hide\tx", "tray\tsideways", "quit"])
    func unknownDaemonLineIsNil(line: String) {
        // "quit" is an agent message, not a daemon one.
        #expect(AgentWireFormat.decodeDaemonMessage(Substring(line)) == nil)
    }

    @Test(arguments: ["", "bogus", "quit\textra", "hud-show", "ready\t2", "ready"])
    func unknownAgentLineIsNil(line: String) {
        #expect(AgentWireFormat.decodeAgentMessage(Substring(line)) == nil)
    }

    @Test(arguments: [
        "hud-update\tonly-one", "hud-text\tx", "help-bar\ttitle", "help-bar\ttitle\t3\tarrows-without-label",
        "tray", "tray\tattention", "problem\ttitle",
    ])
    func wrongFieldCountIsNil(line: String) {
        #expect(AgentWireFormat.decodeDaemonMessage(Substring(line)) == nil)
    }

    @Test(arguments: ["hud-text\tx\t-5", "hud-text\tx\tabc", "hud-text\tx\t+5", "hud-text\tx\t", "help-bar\ttitle\t-1", "hud-text\tx\t99999999999999999999"])
    func badNumbersAreNil(line: String) {
        #expect(AgentWireFormat.decodeDaemonMessage(Substring(line)) == nil)
    }

    @Test(arguments: ["problem\tbad\\x\tbody", "problem\ttitle\tbody\\", "hud-update\ta\\\tb"])
    func invalidEscapeIsNil(line: String) {
        #expect(AgentWireFormat.decodeDaemonMessage(Substring(line)) == nil)
    }

    @Test func overlongLineIsDropped() {
        var splitter = LineSplitter()
        let overlong = [UInt8](repeating: UInt8(ascii: "a"), count: AgentWireFormat.maximumLineBytes + 10)
        var lines = overlong.withUnsafeBytes { splitter.append($0) }
        lines += Array("\nok\n".utf8).withUnsafeBytes { splitter.append($0) }
        #expect(lines == ["ok"])
    }

    @Test func lineOfExactlyTheLimitIsKept() {
        var splitter = LineSplitter()
        let exact = [UInt8](repeating: UInt8(ascii: "a"), count: AgentWireFormat.maximumLineBytes) + [0x0A]
        let lines = exact.withUnsafeBytes { splitter.append($0) }
        #expect(lines.count == 1)
        #expect(lines.first?.count == AgentWireFormat.maximumLineBytes)
    }

    @Test func splitterHandlesPartialChunks() {
        var splitter = LineSplitter()
        var lines: [Substring] = []
        for chunk in ["hud-sh", "ow\nhud-hide\nre", "ady\t1\n"] {
            lines += Array(chunk.utf8).withUnsafeBytes { splitter.append($0) }
        }
        #expect(lines == ["hud-show", "hud-hide", "ready\t1"])
    }

    @Test func splitterKeepsMultibyteCharactersSplitAcrossChunks() {
        var splitter = LineSplitter()
        let bytes = Array("hud-update\t↑\tÄ\n".utf8)
        let middle = bytes.firstIndex(of: 0xE2)! + 1 // inside the three bytes of "↑"
        var lines = Array(bytes[..<middle]).withUnsafeBytes { splitter.append($0) }
        lines += Array(bytes[middle...]).withUnsafeBytes { splitter.append($0) }
        #expect(lines.map { AgentWireFormat.decodeDaemonMessage($0) } == [.hudUpdate(arrows: "↑", label: "Ä")])
    }

    @Test func protocolImportsNothing() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/GestoAgentProtocol")
        let enumerator = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var checked = 0
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            checked += 1
            let text = try String(contentsOf: url, encoding: .utf8)
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                #expect(!line.trimmingCharacters(in: .whitespaces).hasPrefix("import "), "\(url.lastPathComponent): \(line)")
            }
        }
        #expect(checked > 0)
    }
}
