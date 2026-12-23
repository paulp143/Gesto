import Testing
@testable import GestoAgentProtocol

/// The frozen wire lines between the daemon, the agent and the update helper (issue #273). An older daemon
/// can run next to a newer agent for a moment after a self-update, so these lines are a public interface
/// from 1.0 on (dev-docs/public-interface.md §4). Every line is a literal: change one only on purpose, with
/// the SemVer step from that document.
@Suite("Wire contract")
struct WireContractTests {
    static let daemonToAgent: [(DaemonToAgent, String)] = [
        (.hudShow, "hud-show"),
        (.hudUpdate(arrows: "↑→", label: "Copy"), "hud-update\t↑→\tCopy"),
        // Escaping: tab, backslash and newline never appear raw inside a field.
        (.hudUpdate(arrows: "a", label: "x\ty\\z\nw"), "hud-update\ta\tx\\ty\\\\z\\nw"),
        (.hudHide, "hud-hide"),
        (.hudText("Paused", milliseconds: 1500), "hud-text\tPaused\t1500"),
        (.helpBar(title: "Finder", rows: [HelpBarRow(arrows: "←", label: "Back"), HelpBarRow(arrows: "→", label: "Forward")], seconds: 4),
         "help-bar\tFinder\t4\t←\tBack\t→\tForward"),
        (.helpBar(title: "Gesto", rows: [], seconds: 3), "help-bar\tGesto\t3"),
        (.helpBarHide, "help-bar-hide"),
        (.tray(.running), "tray\trunning"),
        (.tray(.paused), "tray\tpaused"),
        (.tray(.attention("No access")), "tray\tattention\tNo access"),
        (.problem(title: "Title", body: "Body"), "problem\tTitle\tBody"),
        (.strokeBegin, "stroke-begin"),
        (.trailPoint, "trail-point"),
        (.overlayStyle(.default), "overlay-style\tscreen\t500\t1000\tscreen\t500\t1000\t4\taccent"),
        (.overlayStyle(OverlayStyleMessage(hud: .pointer, helpBar: .screen(xPermille: 100, yPermille: 200), trailWidth: 12, trailColor: 0x00FF80)),
         "overlay-style\tpointer\t0\t0\tscreen\t100\t200\t12\t00FF80"),
        (.trailEffects(.none), "trail-effects\t0\t0\t100"),
        (.trailEffects(TrailEffectsMessage(showsGlow: true, showsArrow: true, arrowPercent: 150)), "trail-effects\t1\t1\t150"),
        (.updateSetting(enabled: true), "update-setting\t1"),
        (.updateSetting(enabled: false), "update-setting\t0"),
        (.searchMenuOpen([SearchMenuItem(title: "Google", kind: .web(urlTemplate: "https://www.google.com/search?q=%s")),
                          SearchMenuItem(title: "Files", kind: .files)]),
         "search-menu-open\tweb\tGoogle\thttps://www.google.com/search?q=%s\tfiles\tFiles\t"),
        (.searchMenuClose, "search-menu-close"),
        (.launchFiles, "launch-files"),
        // Issue #318: the function menu (1.3.0).
        (.functionMenuOpen(id: 7, items: [FunctionMenuItem(iconName: "mail-reply-sender-symbolic", title: "Reply", shortcutLabel: "Ctrl+R"), FunctionMenuItem(iconName: "", title: "Archive", shortcutLabel: "")]), "function-menu-open\t7\tmail-reply-sender-symbolic\tReply\tCtrl+R\t\tArchive\t"),
        (.functionMenuClose, "function-menu-close"),
        // Issue #336: read the page of a Chromium browser, only while the daemon asks for it.
        // The number counts the questions of the daemon; the answers carry the number of the last one.
        (.pageWatch(enabled: true, number: 3), "page-watch\t1\t3"),
        (.pageWatch(enabled: false, number: 4), "page-watch\t0\t4"),
        (.pageRecheck(number: 5), "page-recheck\t5"),
    ]

    static let agentToDaemon: [(AgentToDaemon, String)] = [
        (.ready(hud: true, trail: true), "ready\t1\t1"),
        (.ready(hud: true, trail: false), "ready\t1\t0"),
        (.ready(hud: false, trail: false), "ready\t0\t0"),
        (.openSettings, "open-settings"),
        (.togglePause, "toggle-pause"),
        (.quit, "quit"),
        (.searchFiles(query: "a\tb"), "search-files\ta\\tb"),
        (.filesLaunchFailed, "files-launch-failed"),
        (.functionMenuChoose(id: 7, index: 2), "function-menu-choose\t7\t2"),
        // Issue #336: host and path only; the path is empty for the root.
        (.page(number: 3, host: "example.com", path: "/docs"), "page\t3\texample.com\t/docs"),
        (.page(number: 3, host: "example.com", path: ""), "page\t3\texample.com\t"),
        (.pageNone(number: 3), "page-none\t3"),
    ]

    static let updateCommands: [(UpdateCommand, String)] = [
        (.setEnabled(true), "update-cmd\tset-enabled\t1"),
        (.setEnabled(false), "update-cmd\tset-enabled\t0"),
        (.checkAtLaunch, "update-cmd\tcheck-at-launch"),
        (.checkNow, "update-cmd\tcheck-now"),
        (.install, "update-cmd\tinstall"),
        (.confirm, "update-cmd\tconfirm"),
        (.cancel, "update-cmd\tcancel"),
    ]

    private static func status(
        _ check: UpdateStatusMessage.Check = .idle, _ install: UpdateStatusMessage.Install = .idle,
        blocker: UpdateStatusMessage.Blocker = .none, debian: Bool = false
    ) -> UpdateEvent {
        .status(UpdateStatusMessage(check: check, install: install, blocker: blocker, isDebianPackage: debian))
    }

    /// A status is nine fields: kind, check (kind, two arguments), install (kind, two arguments), blocker, Debian flag.
    static let updateEvents: [(UpdateEvent, String)] = [
        (.restartRequested, "update-restart"),
        (status(), "update-status\tidle\t\t\tidle\t\t\tnone\t0"),
        (status(.checking), "update-status\tchecking\t\t\tidle\t\t\tnone\t0"),
        (status(.available(version: "1.2.3", installable: true)), "update-status\tavailable\t1.2.3\t1\tidle\t\t\tnone\t0"),
        (status(.available(version: "10.20.30", installable: false)), "update-status\tavailable\t10.20.30\t0\tidle\t\t\tnone\t0"),
        (status(.upToDate(version: "0.0.6")), "update-status\tup-to-date\t0.0.6\t\tidle\t\t\tnone\t0"),
        (status(.noPublishedRelease), "update-status\tnone\t\t\tidle\t\t\tnone\t0"),
        (status(.failed(.network)), "update-status\tfailed\tnetwork\t\tidle\t\t\tnone\t0"),
        (status(.failed(.rateLimited)), "update-status\tfailed\trateLimited\t\tidle\t\t\tnone\t0"),
        (status(.failed(.unexpectedResponse)), "update-status\tfailed\tunexpectedResponse\t\tidle\t\t\tnone\t0"),
        (status(.failed(.unknownCurrentVersion)), "update-status\tfailed\tunknownCurrentVersion\t\tidle\t\t\tnone\t0"),
        (status(.failed(.helperUnavailable)), "update-status\tfailed\thelperUnavailable\t\tidle\t\t\tnone\t0"),
        (status(.idle, .downloading(received: 1024, total: 44_138_620)), "update-status\tidle\t\t\tdownloading\t1024\t44138620\tnone\t0"),
        (status(.idle, .verifying), "update-status\tidle\t\t\tverifying\t\t\tnone\t0"),
        (status(.idle, .awaitingConfirmation(version: "1.2.3")), "update-status\tidle\t\t\tawaiting\t1.2.3\t\tnone\t0"),
        (status(.idle, .installing), "update-status\tidle\t\t\tinstalling\t\t\tnone\t0"),
        (status(.idle, .failed(.network)), "update-status\tidle\t\t\tfailed\tnetwork\t\tnone\t0"),
        (status(.idle, .failed(.unexpectedResponse)), "update-status\tidle\t\t\tfailed\tunexpectedResponse\t\tnone\t0"),
        (status(.idle, .failed(.tooLarge)), "update-status\tidle\t\t\tfailed\ttooLarge\t\tnone\t0"),
        (status(.idle, .failed(.invalidArchive)), "update-status\tidle\t\t\tfailed\tinvalidArchive\t\tnone\t0"),
        (status(.idle, .failed(.signatureInvalid)), "update-status\tidle\t\t\tfailed\tsignatureInvalid\t\tnone\t0"),
        (status(.idle, .failed(.versionMismatch)), "update-status\tidle\t\t\tfailed\tversionMismatch\t\tnone\t0"),
        (status(.idle, .failed(.installFailed)), "update-status\tidle\t\t\tfailed\tinstallFailed\t\tnone\t0"),
        (status(.idle, .failed(.storageFailed)), "update-status\tidle\t\t\tfailed\tstorageFailed\t\tnone\t0"),
        (status(blocker: .systemManaged, debian: true), "update-status\tidle\t\t\tidle\t\t\tsystemManaged\t1"),
        (status(blocker: .notReleaseSigned), "update-status\tidle\t\t\tidle\t\t\tnotReleaseSigned\t0"),
        (status(blocker: .readOnlyVolume), "update-status\tidle\t\t\tidle\t\t\treadOnlyVolume\t0"),
        (status(blocker: .folderNotWritable), "update-status\tidle\t\t\tidle\t\t\tfolderNotWritable\t0"),
        (status(blocker: .notDedicatedFolder), "update-status\tidle\t\t\tidle\t\t\tnotDedicatedFolder\t0"),
    ]

    // MARK: Case names

    /// Exhaustive, no `default`: a new message kind does not compile until it is named here and given a golden line.
    static func kind(_ message: DaemonToAgent) -> String {
        switch message {
        case .hudShow: "hudShow"
        case .hudUpdate: "hudUpdate"
        case .hudHide: "hudHide"
        case .hudText: "hudText"
        case .helpBar: "helpBar"
        case .helpBarHide: "helpBarHide"
        case .tray: "tray"
        case .problem: "problem"
        case .strokeBegin: "strokeBegin"
        case .trailPoint: "trailPoint"
        case .overlayStyle: "overlayStyle"
        case .trailEffects: "trailEffects"
        case .updateSetting: "updateSetting"
        case .searchMenuOpen: "searchMenuOpen"
        case .searchMenuClose: "searchMenuClose"
        case .launchFiles: "launchFiles"
        case .functionMenuOpen: "functionMenuOpen"
        case .functionMenuClose: "functionMenuClose"
        case .pageWatch: "pageWatch"
        case .pageRecheck: "pageRecheck"
        }
    }

    static func kind(_ message: AgentToDaemon) -> String {
        switch message {
        case .ready: "ready"
        case .openSettings: "openSettings"
        case .togglePause: "togglePause"
        case .quit: "quit"
        case .searchFiles: "searchFiles"
        case .filesLaunchFailed: "filesLaunchFailed"
        case .functionMenuChoose: "functionMenuChoose"
        case .page: "page"
        case .pageNone: "pageNone"
        }
    }

    static func kind(_ command: UpdateCommand) -> String {
        switch command {
        case .setEnabled: "setEnabled"
        case .checkAtLaunch: "checkAtLaunch"
        case .checkNow: "checkNow"
        case .install: "install"
        case .confirm: "confirm"
        case .cancel: "cancel"
        }
    }

    static func kind(_ event: UpdateEvent) -> String {
        switch event {
        case .status: "status"
        case .restartRequested: "restartRequested"
        }
    }

    // MARK: Tests

    @Test("daemon to agent lines are stable")
    func daemonToAgentLinesAreStable() {
        for (value, line) in Self.daemonToAgent {
            #expect(AgentWireFormat.encode(value) == line + "\n")
            #expect(AgentWireFormat.decodeDaemonMessage(line[...]) == value)
        }
    }

    @Test("agent to daemon lines are stable")
    func agentToDaemonLinesAreStable() {
        for (value, line) in Self.agentToDaemon {
            #expect(AgentWireFormat.encode(value) == line + "\n")
            #expect(AgentWireFormat.decodeAgentMessage(line[...]) == value)
        }
    }

    @Test("update command lines are stable")
    func updateCommandLinesAreStable() {
        for (value, line) in Self.updateCommands {
            #expect(UpdateWireFormat.encode(value) == line + "\n")
            #expect(UpdateWireFormat.decodeCommand(line[...]) == value)
        }
    }

    @Test("update event lines are stable")
    func updateEventLinesAreStable() {
        for (value, line) in Self.updateEvents {
            #expect(UpdateWireFormat.encode(value) == line + "\n")
            #expect(UpdateWireFormat.decodeEvent(line[...]) == value)
        }
    }

    @Test("every message kind has a golden line")
    func everyKindHasAGoldenLine() {
        #expect(Set(Self.daemonToAgent.map { Self.kind($0.0) }) == [
            "hudShow", "hudUpdate", "hudHide", "hudText", "helpBar", "helpBarHide", "tray", "problem", "strokeBegin",
            "trailPoint", "overlayStyle", "trailEffects", "updateSetting", "searchMenuOpen", "searchMenuClose", "launchFiles",
            "functionMenuOpen", "functionMenuClose", "pageWatch", "pageRecheck",
        ])
        #expect(Set(Self.agentToDaemon.map { Self.kind($0.0) }) == [
            "ready", "openSettings", "togglePause", "quit", "searchFiles", "filesLaunchFailed", "functionMenuChoose",
            "page", "pageNone",
        ])
        #expect(Set(Self.updateCommands.map { Self.kind($0.0) }) == [
            "setEnabled", "checkAtLaunch", "checkNow", "install", "confirm", "cancel",
        ])
        #expect(Set(Self.updateEvents.map { Self.kind($0.0) }) == ["status", "restartRequested"])
    }

    @Test("every failure and blocker value has a golden status line")
    func everyStatusValueHasAGoldenLine() {
        let lines = Self.updateEvents.map(\.1).joined(separator: "\n")
        for failure in UpdateStatusMessage.CheckFailure.allCases {
            #expect(lines.contains("\tfailed\t\(failure.rawValue)\t"), "\(failure)")
        }
        for failure in UpdateStatusMessage.InstallFailure.allCases {
            #expect(lines.contains("\tfailed\t\(failure.rawValue)\t\tnone"), "\(failure)")
        }
        for blocker in UpdateStatusMessage.Blocker.allCases {
            #expect(lines.contains("\t\(blocker.rawValue)\t"), "\(blocker)")
        }
    }

    @Test("lines from before the trail field still decode")
    func legacyReadyLinesStillDecode() {
        #expect(AgentWireFormat.decodeAgentMessage("ready\t1") == .ready(hud: true, trail: false))
        #expect(AgentWireFormat.decodeAgentMessage("ready\t0") == .ready(hud: false, trail: false))
    }

    @Test("unknown kinds are dropped by every decoder")
    func unknownLinesAreDropped() {
        let line: Substring = "futureKind\tx"
        #expect(AgentWireFormat.decodeDaemonMessage(line) == nil)
        #expect(AgentWireFormat.decodeAgentMessage(line) == nil)
        #expect(UpdateWireFormat.decodeCommand(line) == nil)
        #expect(UpdateWireFormat.decodeEvent(line) == nil)
    }

    @Test("the longest line is 16 384 bytes")
    func maximumLineLengthIsStable() {
        #expect(AgentWireFormat.maximumLineBytes == 16_384)
        #expect(AgentWireFormat.maximumQueryBytes == 1024)
    }
}
