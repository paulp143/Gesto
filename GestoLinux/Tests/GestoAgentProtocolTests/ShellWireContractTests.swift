import Foundation
import Testing
@testable import GestoAgentProtocol

/// The lines between the daemon and the GNOME Shell extension. Both sides read them from
/// `Tests/Fixtures/shell-wire.json`; the JavaScript side is `GnomeExtension/tests/wire.test.js`.
@Suite("Shell wire contract")
struct ShellWireContractTests {
    private struct Entry: Decodable {
        let name: String
        let line: String
    }

    /// Bytes as they arrive, for what a JSON string cannot hold.
    private struct RawEntry: Decodable {
        let name: String
        let hex: String
    }

    private struct Fixture: Decodable {
        let rawShellLines: [RawEntry]
        let rawDaemonLines: [RawEntry]
        let protocolVersion: Int
        let maximumLineBytes: Int
        let maximumSelectionBytes: Int
        let shellToDaemon: [Entry]
        let daemonToShell: [Entry]
        let invalidShellLines: [String]
        let invalidDaemonLines: [String]
    }

    private static func fixture() throws -> Fixture {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/shell-wire.json")
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    /// The one line `hex` holds, split from its bytes as a connection does it.
    private static func rawLine(_ hex: String) throws -> Substring {
        let digits = Array(hex)
        let bytes = try stride(from: 0, to: digits.count, by: 2).map {
            try #require(UInt8(String(digits[$0...($0 + 1)]), radix: 16))
        }
        var splitter = LineSplitter()
        let lines = bytes.withUnsafeBytes { splitter.append($0) }
        #expect(lines.count == 1)
        return try #require(lines.first)
    }

    private static func window(
        _ id: UInt32, normal: Bool, _ wmClass: String, _ instance: String, _ sandbox: String, _ gtk: String
    ) -> ShellToDaemon {
        .focus(ShellWindow(id: id, isNormal: normal, wmClass: wmClass, instance: instance, sandboxAppID: sandbox, gtkAppID: gtk))
    }

    private static let shellMessages: [String: ShellToDaemon] = [
        "hello-main": .hello(protocolVersion: 1, role: .main, extensionVersion: "1.4.0", shellVersion: "46.0"),
        "hello-probe": .hello(protocolVersion: 1, role: .probe, extensionVersion: "1.4.0", shellVersion: "46.0"),
        "focus": window(42, normal: true, "brave-browser", "brave-browser", "", ""),
        "focus-dialog": window(4_294_967_295, normal: false, "org.gnome.Nautilus", "", "org.gnome.Nautilus", "a\tb"),
        "focus-none": .focusNone,
        "layout": .layout(name: "de", variant: "nodeadkeys"),
        "layout-plain": .layout(name: "us", variant: ""),
        "modifiers-match": .modifiersMatch(id: 9_223_372_036_854_775_807, matches: true),
        "modifiers-mismatch": .modifiersMatch(id: 8, matches: false),
        "modifiers-released": .modifiersReleased(id: 9),
        "trigger-down": .triggerDown,
        "trigger-up": .triggerUp,
        "trigger-unavailable": .triggerUnavailable,
        "selection": .selection(id: 3, text: PrivateText("Grüße\n\tund \\n")),
        "selection-emoji": .selection(id: 5, text: PrivateText("a😀👨‍👩‍👧b")),
        "selection-crlf": .selection(id: 6, text: PrivateText("one\r\ntwo")),
        "selection-none": .selectionNone(id: 4),
        "search-menu-choose": .searchMenuChoose(id: 3, row: 1),
        "search-menu-closed": .searchMenuClosed(id: 3),
        "uri-launch-failed": .uriLaunchFailed,
        "function-menu-choose": .functionMenuChoose(menuID: 7, row: 2),
        "files-launch-failed": .filesLaunchFailed,
    ]

    private static let daemonMessages: [String: DaemonToShell] = [
        "welcome": .welcome(protocolVersion: 1),
        "reject": .reject(protocolVersion: 1),
        "modifiers-query": .modifiersQuery(id: 9_223_372_036_854_775_807, mask: 4),
        "modifiers-query-none": .modifiersQuery(id: 1, mask: 0),
        "modifiers-wait": .modifiersWait(id: 2, mask: 15),
        "modifiers-wait-cancel": .modifiersWaitCancel(id: 2),
        "trigger-watch-none": .triggerWatch(.off),
        "trigger-watch-key": .triggerWatch(.key(code: 67, mask: 2)),
        "trigger-watch-modifiers": .triggerWatch(.modifiers(mask: 6)),
        "trigger-replay": .triggerReplay,
        "selection-read": .selectionRead(id: 3),
        "search-menu-show": .searchMenuShow(id: 3, titles: ["Google", "Dateien\tx"]),
        "search-menu-hide": .searchMenuHide,
        "open-uri": .openURI(PrivateText("https://example.org/?q=a%20b")),
        "hud-update-empty": .overlay(.hudUpdate(arrows: "", label: "")),
        "hud-update-emoji": .overlay(.hudUpdate(arrows: "↑", label: "📋 Copy")),
        "hud-text-crlf": .overlay(.hudText("a\r\nb", milliseconds: 10)),
        "hud-show": .overlay(.hudShow),
        "hud-update": .overlay(.hudUpdate(arrows: "↑→", label: "Copy")),
        "hud-hide": .overlay(.hudHide),
        "hud-text": .overlay(.hudText("Paused", milliseconds: 1500)),
        "help-bar": .overlay(.helpBar(
            title: "Finder", rows: [HelpBarRow(arrows: "←", label: "Back"), HelpBarRow(arrows: "→", label: "Forward")], seconds: 4
        )),
        "help-bar-empty": .overlay(.helpBar(title: "Gesto", rows: [], seconds: 3)),
        "help-bar-hide": .overlay(.helpBarHide),
        "stroke-begin": .overlay(.strokeBegin),
        "trail-point": .overlay(.trailPoint),
        "overlay-style": .overlay(.overlayStyle(OverlayStyleMessage(
            hud: .pointer, helpBar: .screen(xPermille: 100, yPermille: 200), trailWidth: 12, trailColor: 0x00FF80
        ))),
        "overlay-style-accent": .overlay(.overlayStyle(.default)),
        "trail-effects": .overlay(.trailEffects(TrailEffectsMessage(showsGlow: true, showsArrow: false, arrowPercent: 150))),
        "function-menu-open": .overlay(.functionMenuOpen(id: 7, items: [
            FunctionMenuItem(iconName: "mail-reply-sender-symbolic", title: "Reply", shortcutLabel: "Ctrl+R"),
            FunctionMenuItem(iconName: "", title: "Archive", shortcutLabel: ""),
        ])),
        "function-menu-close": .overlay(.functionMenuClose),
        "launch-files": .overlay(.launchFiles),
    ]

    @Test func theLimitsMatchTheFixture() throws {
        let fixture = try Self.fixture()
        #expect(ShellWireFormat.protocolVersion == fixture.protocolVersion)
        #expect(AgentWireFormat.maximumLineBytes == fixture.maximumLineBytes)
        #expect(ShellWireFormat.maximumSelectionBytes == fixture.maximumSelectionBytes)
    }

    @Test func everyShellLineIsFrozenInBothDirections() throws {
        let fixture = try Self.fixture()
        #expect(Set(fixture.shellToDaemon.map(\.name)) == Set(Self.shellMessages.keys))
        for entry in fixture.shellToDaemon {
            let message = try #require(Self.shellMessages[entry.name], "\(entry.name)")
            #expect(ShellWireFormat.encode(message) == entry.line + "\n", "\(entry.name)")
            #expect(ShellWireFormat.decodeShellMessage(Substring(entry.line)) == message, "\(entry.name)")
        }
    }

    @Test func everyDaemonLineIsFrozenInBothDirections() throws {
        let fixture = try Self.fixture()
        #expect(Set(fixture.daemonToShell.map(\.name)) == Set(Self.daemonMessages.keys))
        for entry in fixture.daemonToShell {
            let message = try #require(Self.daemonMessages[entry.name], "\(entry.name)")
            #expect(ShellWireFormat.encode(message) == entry.line + "\n", "\(entry.name)")
            #expect(ShellWireFormat.decodeDaemonMessage(Substring(entry.line)) == message, "\(entry.name)")
        }
    }

    @Test func drawingLinesAreTheAgentLines() throws {
        for message in Self.daemonMessages.values {
            guard case .overlay(let drawing) = message else { continue }
            #expect(ShellWireFormat.encode(message) == AgentWireFormat.encode(drawing))
        }
    }

    @Test func damagedLinesAreDropped() throws {
        let fixture = try Self.fixture()
        for line in fixture.invalidShellLines {
            #expect(ShellWireFormat.decodeShellMessage(Substring(line)) == nil, "\(line)")
        }
        for line in fixture.invalidDaemonLines {
            #expect(ShellWireFormat.decodeDaemonMessage(Substring(line)) == nil, "\(line)")
        }
    }

    @Test(arguments: [
        DaemonToAgent.tray(.running),
        .problem(title: "Title", body: "Body"),
        .updateSetting(enabled: true),
        .searchMenuOpen([SearchMenuItem(title: "Files", kind: .files)]),
        .searchMenuClose,
    ])
    func agentOnlyMessagesNeverGoToTheShell(message: DaemonToAgent) {
        #expect(ShellWireFormat.encode(DaemonToShell.overlay(message)) == nil)
    }

    @Test func aFullSelectionOfTabsFitsIntoOneLine() throws {
        let text = String(repeating: "\t", count: ShellWireFormat.maximumSelectionBytes)
        let line = ShellWireFormat.encode(ShellToDaemon.selection(id: .max, text: PrivateText(text)))
        #expect(line.utf8.count - 1 <= AgentWireFormat.maximumLineBytes)
        let decoded = ShellWireFormat.decodeShellMessage(line.dropLast())
        #expect(decoded == .selection(id: .max, text: PrivateText(text)))
    }

    @Test func aSelectionAboveTheLimitIsDropped() {
        let text = String(repeating: "a", count: ShellWireFormat.maximumSelectionBytes + 1)
        #expect(ShellWireFormat.decodeShellMessage("selection\t1\t\(text)") == nil)
    }

    @Test func aLineAboveTheLimitIsDropped() {
        let name = String(repeating: "a", count: AgentWireFormat.maximumLineBytes)
        #expect(ShellWireFormat.decodeShellMessage("layout\t\(name)\t") == nil)
        #expect(ShellWireFormat.decodeDaemonMessage("open-uri\thttps://\(name)") == nil)
    }

    /// A message ends up in a log line by accident easily; the selected text must not come with it.
    @Test func theSelectedTextHasNoTextualForm() {
        expectNoTextualForm(of: "secret", in: ShellToDaemon.selection(id: 1, text: PrivateText("secret")))
    }

    /// The search address carries the selected text.
    @Test func theAddressToOpenHasNoTextualForm() {
        expectNoTextualForm(of: "secret", in: DaemonToShell.openURI(PrivateText("https://example.org/?q=secret")))
    }

    private func expectNoTextualForm(of secret: String, in message: some Any) {
        for text in ["\(message)", String(describing: message), String(reflecting: message)] {
            #expect(!text.contains(secret), "\(text)")
        }
        var dumped = ""
        dump(message, to: &dumped)
        #expect(!dumped.contains(secret), "\(dumped)")
    }

    @Test func rawShellBytesAreReadTheSameWay() throws {
        let expected: [String: ShellToDaemon] = ["broken-utf8": .layout(name: "a\u{FFFD}", variant: "b")]
        let entries = try Self.fixture().rawShellLines
        #expect(Set(entries.map(\.name)) == Set(expected.keys))
        for entry in entries {
            #expect(ShellWireFormat.decodeShellMessage(try Self.rawLine(entry.hex)) == expected[entry.name], "\(entry.name)")
        }
    }

    @Test func rawDaemonBytesAreReadTheSameWay() throws {
        // "byte-order-mark" is not in the list: a line that starts with one is an unknown kind.
        let expected: [String: DaemonToShell] = ["broken-utf8": .overlay(.hudText("a\u{FFFD}b", milliseconds: 5))]
        let entries = try Self.fixture().rawDaemonLines
        #expect(Set(entries.map(\.name)) == ["broken-utf8", "byte-order-mark"])
        for entry in entries {
            #expect(ShellWireFormat.decodeDaemonMessage(try Self.rawLine(entry.hex)) == expected[entry.name], "\(entry.name)")
        }
    }
}
