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
        // Issue #177: trail and overlay settings.
        .strokeBegin,
        .trailPoint,
        .overlayStyle(.default),
        .trailEffects(TrailEffectsMessage(showsGlow: true, showsArrow: false, arrowPercent: 200)),
        .overlayStyle(OverlayStyleMessage(hud: .pointer, helpBar: .screen(xPermille: 250, yPermille: 100), trailWidth: 7, trailColor: 0xFF8800)),
        .overlayStyle(OverlayStyleMessage(hud: .screen(xPermille: 0, yPermille: 1000), helpBar: .pointer, trailWidth: 1, trailColor: 0x00000A)),
        // Issue #207: the update setting.
        .updateSetting(enabled: true),
        .updateSetting(enabled: false),
        // Issue #230: the search menu.
        .searchMenuOpen([SearchMenuItem(title: "Google", kind: .web(urlTemplate: "https://www.google.com/search?q=%s")), SearchMenuItem(title: "Dateien", kind: .files)]),
        .searchMenuOpen([SearchMenuItem(title: "A\tB", kind: .web(urlTemplate: "https://a.example/?q=%s")), SearchMenuItem(title: "Zeile\nzwei", kind: .files), SearchMenuItem(title: "Back\\slash", kind: .files)]),
        .searchMenuOpen((0..<SearchMenuItem.maximumCount).map { SearchMenuItem(title: "Eintrag \($0)", kind: .web(urlTemplate: "https://a.example/?q=%s&n=\($0)")) }),
        .searchMenuOpen((0..<SearchMenuItem.maximumCount).map { SearchMenuItem(title: "Eintrag \($0)", kind: .web(urlTemplate: "https://a.example/" + String(repeating: "x", count: 100) + "?q=%s")) }),
        .searchMenuClose,
        .launchFiles,
        // Issue #318: the function menu (1.3.0).
        .functionMenuOpen(id: 1, items: [FunctionMenuItem(iconName: "", title: "A\tB", shortcutLabel: "Strg+R")]),
        .functionMenuOpen(id: 2, items: (0..<FunctionMenuItem.maximumCount).map { FunctionMenuItem(iconName: "x-symbolic", title: "Eintrag \($0)", shortcutLabel: "") }),
        .functionMenuClose,
        .pageWatch(enabled: true, number: 1), .pageWatch(enabled: false, number: 7), .pageRecheck(number: 8),
    ]

    static let agentMessages: [AgentToDaemon] = [
        .ready(hud: true, trail: true), .ready(hud: true, trail: false), .ready(hud: false, trail: false), .openSettings, .togglePause, .quit,
        .searchFiles(query: "Straße ü"), .filesLaunchFailed,
        .functionMenuChoose(id: 3, index: 0),
        .page(number: 1, host: "example.com", path: "/a/b"), .page(number: 2, host: "example.com", path: ""),
        .pageNone(number: 3),
    ]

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

    @Test(arguments: ["", "bogus", "quit\textra", "hud-show", "ready\t2", "ready", "ready\t1\t2", "ready\t1\t1\t1"])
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

    // MARK: Issue #177

    @Test func anOldAgentsReadyLineMeansNoTrail() {
        #expect(AgentWireFormat.decodeAgentMessage("ready\t1") == .ready(hud: true, trail: false))
        #expect(AgentWireFormat.decodeAgentMessage("ready\t0") == .ready(hud: false, trail: false))
    }

    @Test func readyWritesBothFlags() {
        #expect(AgentWireFormat.encode(AgentToDaemon.ready(hud: true, trail: false)) == "ready\t1\t0\n")
        #expect(AgentWireFormat.encode(AgentToDaemon.ready(hud: true, trail: true)) == "ready\t1\t1\n")
    }

    @Test func overlayStyleHasTheDocumentedFields() {
        let style = OverlayStyleMessage(hud: .pointer, helpBar: .screen(xPermille: 250, yPermille: 100), trailWidth: 7, trailColor: 0xFF8800)
        #expect(AgentWireFormat.encode(DaemonToAgent.overlayStyle(style)) == "overlay-style\tpointer\t0\t0\tscreen\t250\t100\t7\tFF8800\n")
        #expect(AgentWireFormat.encode(DaemonToAgent.overlayStyle(.default)) == "overlay-style\tscreen\t500\t1000\tscreen\t500\t1000\t4\taccent\n")
    }

    @Test func overlayStyleColorIsReadInAnyCase() {
        let line = Substring("overlay-style\tpointer\t0\t0\tpointer\t0\t0\t4\tff8800")
        #expect(AgentWireFormat.decodeDaemonMessage(line) ==
            .overlayStyle(OverlayStyleMessage(hud: .pointer, helpBar: .pointer, trailWidth: 4, trailColor: 0xFF8800)))
    }

    @Test(arguments: [
        "overlay-style\tscreen\t1001\t0\tpointer\t0\t0\t4\taccent",
        "trail-effects\t1\t1",
        "trail-effects\t2\t1\t100",
        "trail-effects\t1\t1\t49",
        "trail-effects\t1\t1\t201",
        "overlay-style\tscreen\t0\t1001\tpointer\t0\t0\t4\taccent",
        "overlay-style\tpointer\t0\t0\tpointer\t0\t0\t0\taccent",
        "overlay-style\tpointer\t0\t0\tpointer\t0\t0\t33\taccent",
        "overlay-style\tpointer\t0\t0\tpointer\t0\t0\t4\t12345",
        "overlay-style\tpointer\t0\t0\tpointer\t0\t0\t4\taccent2",
        "overlay-style\tpointer\t0\t0\tpointer\t0\t0\t4\tGGGGGG",
        "overlay-style\tpointer\t0\t0\tpointer\t0\t0\t4\t#FF8800",
        "overlay-style\tcenter\t0\t0\tpointer\t0\t0\t4\taccent",
        "overlay-style\tpointer\t0\t0\tpointer\t0\t0\t4",
        "overlay-style\tpointer\t0\t0\tpointer\t0\t0\t4\taccent\textra",
        "overlay-style\tpointer\t-1\t0\tpointer\t0\t0\t4\taccent",
        "stroke-begin\textra",
        "trail-point\textra",
    ])
    func malformedTrailAndStyleLinesAreDropped(line: String) {
        #expect(AgentWireFormat.decodeDaemonMessage(Substring(line)) == nil)
    }

    // MARK: Issue #207

    @Test func updateSettingHasTheDocumentedFields() {
        #expect(AgentWireFormat.encode(DaemonToAgent.updateSetting(enabled: true)) == "update-setting\t1\n")
        #expect(AgentWireFormat.encode(DaemonToAgent.updateSetting(enabled: false)) == "update-setting\t0\n")
    }

    @Test(arguments: ["update-setting", "update-setting\t2", "update-setting\t", "update-setting\ttrue", "update-setting\t1\t1"])
    func malformedUpdateSettingLinesAreDropped(line: String) {
        #expect(AgentWireFormat.decodeDaemonMessage(Substring(line)) == nil)
    }

    // MARK: Search menu (issue #230)

    private static func openLine(_ fields: [String]) -> Substring {
        Substring((["search-menu-open"] + fields).joined(separator: "\t"))
    }

    private static let webRow = ["web", "Google", "https://www.google.com/search?q=%s"]

    @Test func searchMenuOpenWithSixteenRowsIsAccepted() {
        let fields = (0..<16).flatMap { _ in Self.webRow }
        #expect(AgentWireFormat.decodeDaemonMessage(Self.openLine(fields)) != nil)
    }

    @Test func searchMenuOpenWithSeventeenRowsIsRejected() {
        let fields = (0..<17).flatMap { _ in Self.webRow }
        #expect(AgentWireFormat.decodeDaemonMessage(Self.openLine(fields)) == nil)
    }

    @Test(arguments: [
        [],
        ["web", "Google", "https://a.example/?q=%s", "files"],
        ["ftp", "Google", "https://a.example/?q=%s"],
        ["web", "Google", ""],
        ["files", "Dateien", "https://a.example/?q=%s"],
        ["files", "", ""],
        ["web", "", "https://a.example/?q=%s"],
        ["files", "Dateien", "bad\\x"],
        ["web", "Bad\\x", "https://a.example/?q=%s"],
    ])
    func malformedSearchMenuOpenIsRejected(fields: [String]) {
        #expect(AgentWireFormat.decodeDaemonMessage(Self.openLine(fields)) == nil)
    }

    @Test func searchMenuCommandsWithFieldsAreRejected() {
        #expect(AgentWireFormat.decodeDaemonMessage("search-menu-close\tx") == nil)
        #expect(AgentWireFormat.decodeDaemonMessage("launch-files\tx") == nil)
        #expect(AgentWireFormat.decodeAgentMessage("files-launch-failed\tx") == nil)
    }

    @Test func searchFilesRejectsEmptyOversizedAndMultiFieldLines() {
        #expect(AgentWireFormat.decodeAgentMessage("search-files") == nil)
        #expect(AgentWireFormat.decodeAgentMessage("search-files\t") == nil)
        #expect(AgentWireFormat.decodeAgentMessage("search-files\ta\tb") == nil)
        #expect(AgentWireFormat.decodeAgentMessage("search-files\tab\\x") == nil)
        let limit = AgentWireFormat.maximumQueryBytes
        #expect(AgentWireFormat.decodeAgentMessage(Substring("search-files\t" + String(repeating: "a", count: limit))) != nil)
        #expect(AgentWireFormat.decodeAgentMessage(Substring("search-files\t" + String(repeating: "a", count: limit + 1))) == nil)
    }

    @Test func aFullLengthTypableQueryFitsTheWireLimit() {
        for character in ["€", "u\u{0308}"] {
            let query = String(repeating: character, count: 200)
            #expect(query.utf8.count <= AgentWireFormat.maximumQueryBytes)
            let message = AgentToDaemon.searchFiles(query: query)
            #expect(AgentWireFormat.decodeAgentMessage(Self.line(AgentWireFormat.encode(message))) == message)
        }
    }

    // MARK: Function menu (issue #318, 1.3.0)

    @Test func functionMenuOpenRejectsEmptyTitle() {
        #expect(AgentWireFormat.decodeDaemonMessage("function-menu-open\t1\ticon\t\tx") == nil)
    }

    @Test func functionMenuOpenRejectsWrongFieldCount() {
        #expect(AgentWireFormat.decodeDaemonMessage("function-menu-open\t1\ticon\tTitle") == nil)
    }

    @Test func functionMenuOpenRejectsTooManyRows() {
        let rows = (0...FunctionMenuItem.maximumCount).map { "\tx\tRow \($0)\t" }.joined()
        #expect(AgentWireFormat.decodeDaemonMessage(Substring("function-menu-open\t1" + rows)) == nil)
    }

    @Test func functionMenuOpenRejectsBadID() {
        #expect(AgentWireFormat.decodeDaemonMessage("function-menu-open\tx\ticon\tTitle\tlabel") == nil)
    }

    @Test func functionMenuChooseRejectsNonNumbers() {
        #expect(AgentWireFormat.decodeAgentMessage("function-menu-choose\ta\t1") == nil)
        #expect(AgentWireFormat.decodeAgentMessage("function-menu-choose\t1") == nil)
    }

    /// The number of the question goes with it and comes back with the answer (issue #336).
    @Test(arguments: [
        "page-watch", "page-watch\t1", "page-watch\t2\t1", "page-watch\t\t1", "page-watch\t1\t", "page-watch\t1\t-1",
        "page-watch\t1\tx", "page-watch\ttrue\t1", "page-watch\t1\t1\t1",
    ])
    func pageWatchRejectsBadLines(line: String) {
        #expect(AgentWireFormat.decodeDaemonMessage(Substring(line)) == nil)
    }

    @Test(arguments: [
        "page-recheck", "page-recheck\t", "page-recheck\tx", "page-recheck\t-1", "page-recheck\t1\t1",
    ])
    func pageRecheckRejectsBadLines(line: String) {
        #expect(AgentWireFormat.decodeDaemonMessage(Substring(line)) == nil)
    }

    /// A page needs a number and a host; the address is bounded so a damaged line is not taken whole.
    @Test(arguments: [
        "page", "page\t", "page\t1", "page\t1\texample.com", "page\t1\t\t/a", "page\t1\texample.com\t/a\textra",
        "page\texample.com\t/a", "page\tx\texample.com\t/a", "page\t-1\texample.com\t/a", "page-none", "page-none\tx",
        "page-none\t1\textra", "page\t1\texample.com\t/bad\\x",
    ])
    func pageRejectsDamagedLines(line: String) {
        #expect(AgentWireFormat.decodeAgentMessage(Substring(line)) == nil)
    }

    @Test func pageRejectsOverlongHostAndPath() {
        let host = String(repeating: "a", count: AgentWireFormat.maximumPageHostBytes + 1)
        #expect(AgentWireFormat.decodeAgentMessage(Substring("page\t1\t\(host)\t/")) == nil)
        let path = "/" + String(repeating: "a", count: AgentWireFormat.maximumPagePathBytes)
        #expect(AgentWireFormat.decodeAgentMessage(Substring("page\t1\texample.com\t\(path)")) == nil)
        let longest = "/" + String(repeating: "a", count: AgentWireFormat.maximumPagePathBytes - 1)
        #expect(AgentWireFormat.decodeAgentMessage(Substring("page\t1\texample.com\t\(longest)")) != nil)
    }

    @Test func theNumberComesBackWithTheAnswer() {
        #expect(AgentWireFormat.decodeAgentMessage("page\t42\texample.com\t/a") == .page(number: 42, host: "example.com", path: "/a"))
        #expect(AgentWireFormat.decodeAgentMessage("page-none\t42") == .pageNone(number: 42))
        #expect(AgentWireFormat.decodeDaemonMessage("page-watch\t1\t42") == .pageWatch(enabled: true, number: 42))
    }

    @Test func functionMenuOpenEscapesTitles() {
        let message = DaemonToAgent.functionMenuOpen(id: 4, items: [FunctionMenuItem(iconName: "", title: "Zeile\neins\tund\\", shortcutLabel: "")])
        let line = AgentWireFormat.encode(message).dropLast()
        #expect(AgentWireFormat.decodeDaemonMessage(Substring(line)) == message)
    }
}
