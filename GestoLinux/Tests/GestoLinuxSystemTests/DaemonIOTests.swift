#if os(Linux)
import Foundation
import Glibc
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit
import Testing
@testable import GestoLinuxSystem

@MainActor
private final class FakeSource: DaemonInputSource {
    var onReaderStopped: (@MainActor () -> Void)?
    var arguments: DaemonIO.SourceArguments?
    private(set) var isRunning = false

    func start() throws(GestureInputError) { isRunning = true }
    func stop() { isRunning = false }
    func setTrigger(_ trigger: GestureTrigger) {}
    func sendKeyInput(_ input: TriggerKeyInput) {}
    func setRecognizerConfiguration(_ configuration: RecognizerConfiguration) {}
    private(set) var probes: [Int32?] = []
    private(set) var cancelledKeyStrokes = 0

    func setShellProbe(_ descriptor: Int32?) { probes.append(descriptor) }
    func cancelKeyStroke() { cancelledKeyStrokes += 1 }
    /// What the reader was last told, and every start of it: the block must survive a pause (issue #336).
    private(set) var gesturesBlocked = false
    func setGesturesBlocked(_ blocked: Bool) { gesturesBlocked = blocked }

    func press() { arguments?.onStrokeProgress(.pressed) }
    func finish(_ directions: [Direction]) { arguments?.onStrokeEnd(.gesture(Gesture(directions))) }
}

@MainActor
private final class FakeKeyboard: KeyStrokeSink {
    var strokes: [LinuxKeyStroke] = []

    func send(_ stroke: LinuxKeyStroke) -> Bool {
        strokes.append(stroke)
        return true
    }

    func close() {}
}

@MainActor
private final class RecordingDesktop: DesktopBackend {
    var events: DesktopEvents?
    var sent: [DaemonToAgent] = []

    func start(_ events: DesktopEvents) { self.events = events }
    func stop() {}
    /// The window the daemon reads again when it needs more than the change told (a settings dialog).
    var frontWindow: ActiveWindow?
    func activeWindow() -> ActiveWindow? { frontWindow }
    func keyboardLayout() -> DesktopKeyboardLayout? { nil }
    func modifiersHeld(_ completion: @escaping @MainActor (Bool) -> Void) { completion(false) }
    var triggerAvailability: TriggerAvailability = .available([])
    private(set) var triggers: [GestureTrigger] = []
    func sendOverlay(_ message: DaemonToAgent) { sent.append(message) }
    func useTrigger(_ trigger: GestureTrigger) { triggers.append(trigger) }
    /// Whether the trigger keys are given back to the apps (a pause or a blocked page), and how often it changed.
    private(set) var isTriggerSuspended = false
    private(set) var triggerSuspensions = 0
    func suspendTrigger() {
        isTriggerSuspended = true
        triggerSuspensions += 1
    }
    func resumeTrigger() { isTriggerSuspended = false }
    func strokePressed() {}
    func strokeEnded() {}
    /// Kept until the test lets the modifiers go.
    var waiting: [@MainActor () -> Void] = []
    func whenReleased(_ modifiers: PointerModifiers, _ action: @escaping @MainActor () -> Void) {
        waiting.append(action)
    }
    func replayTriggerKey() -> Bool { false }

    var searchMenuOpenings: Int {
        sent.filter { if case .searchMenuOpen = $0 { true } else { false } }.count
    }

    var styles: Int {
        sent.filter { if case .overlayStyle = $0 { true } else { false } }.count
    }

    var helpBarLabels: [String] {
        sent.reversed().lazy.compactMap { if case .helpBar(_, let rows, _) = $0 { rows.map(\.label) } else { nil } }.first ?? []
    }
}

/// The agent, which answers for itself when the test says so.
@MainActor
private final class FakeAgent: AgentLink {
    var onEnded: (@MainActor () -> Void)?
    var onMessage: (@MainActor (AgentToDaemon) -> Void)?
    private(set) var sent: [DaemonToAgent] = []
    private(set) var isStarted = false

    func start() -> Bool {
        isStarted = true
        return true
    }
    /// So many of the next messages do not fit into the socket; `sent` holds only the ones that did.
    var refusals = 0
    private(set) var refused: [DaemonToAgent] = []
    func send(_ message: DaemonToAgent) -> Bool {
        guard refusals == 0 else {
            refusals -= 1
            refused.append(message)
            return false
        }
        sent.append(message)
        return true
    }
    func stop() { isStarted = false }

    var pageWatches: [Bool] {
        sent.compactMap { if case .pageWatch(let enabled, _) = $0 { enabled } else { nil } }
    }

    /// The number of the last question; the agent answers with it.
    var lastNumber: Int {
        sent.reversed().lazy.compactMap {
            switch $0 {
            case .pageWatch(_, let number), .pageRecheck(let number): number
            default: nil
            }
        }.first ?? 0
    }

    var rechecks: Int {
        sent.filter { if case .pageRecheck = $0 { true } else { false } }.count
    }

    /// The agent reports the page for its last question, as it does.
    func reportPage(_ host: String, _ path: String) { say(.page(number: lastNumber, host: host, path: path)) }
    func reportNone() { say(.pageNone(number: lastNumber)) }

    /// The agent says something.
    func say(_ message: AgentToDaemon) { onMessage?(message) }
    /// The agent ends by itself, as the connection tells.
    func end() { onEnded?() }
}

@MainActor
private final class ManualTimer: LinuxOneShotTimer {
    private(set) var milliseconds: Int?
    private var action: (@MainActor () -> Void)?

    var isPending: Bool { action != nil }

    func schedule(afterMilliseconds: Int, _ action: @escaping @MainActor () -> Void) {
        milliseconds = afterMilliseconds
        self.action = action
    }

    func cancel() { action = nil }

    func fire() {
        let pending = action
        action = nil
        pending?()
    }
}

@MainActor
private final class ManualTimers {
    var all: [ManualTimer] = []
    var pending: [ManualTimer] { all.filter(\.isPending) }
}

/// The real `DaemonApp` on a GNOME Wayland session with everything that touches the machine replaced.
@MainActor
private struct Daemon {
    let directory: URL
    let source = FakeSource()
    let keyboard = FakeKeyboard()
    let desktop = RecordingDesktop()
    /// Only when the test asks for an agent; the daemon then starts it.
    let agent: FakeAgent?
    let timers = ManualTimers()
    let app: DaemonApp

    /// `oldExtension`: a copy of the extension in the home folder that an earlier version installed. `blocking`:
    /// the settings of the website list (issue #336); the daemon then has an agent.
    init(oldExtension: Bool = false, trigger: GestureTrigger? = nil, blocking: GestoSettings? = nil) throws {
        var template = Array("/tmp/gesto-daemon-XXXXXX".utf8CString)
        directory = URL(fileURLWithPath: String(cString: try #require(mkdtemp(&template))))
        if let trigger {
            let settings = LinuxSettingsFile(directory: directory.appendingPathComponent("config/gesto").path)
            try #require(settings.update { $0.setGestureTrigger(trigger) } != nil)
        }
        if let blocking {
            let settings = LinuxSettingsFile(directory: directory.appendingPathComponent("config/gesto").path)
            try #require(settings.update { $0 = blocking } != nil)
        }
        agent = blocking == nil ? nil : FakeAgent()
        let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../..")
        var data = package.appendingPathComponent("Resources").standardized
        if oldExtension {
            // The profiles of the package and an extension that is newer than the installed one.
            let own = directory.appendingPathComponent("data")
            try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: data.appendingPathComponent("profiles"), to: own.appendingPathComponent("profiles"))
            data = own
            for (folder, version) in [(own.appendingPathComponent("gnome-extension"), "2.0.0"), (Self.installed(directory), "1.0.0")] {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Data(#"{"version-name": "\#(version)"}"#.utf8).write(to: folder.appendingPathComponent("metadata.json"))
            }
        }
        let environment = [
            "HOME": directory.path,
            "XDG_CONFIG_HOME": directory.appendingPathComponent("config").path,
            "XDG_RUNTIME_DIR": directory.path,
            "XDG_SESSION_TYPE": "wayland",
            "XDG_CURRENT_DESKTOP": "GNOME",
            "GESTO_DATA_DIR": data.path,
        ]
        let source = source
        let keyboard = keyboard
        let desktop = desktop
        var io = DaemonIO.withoutDevices(
            makeSource: {
                source.arguments = $0
                return source
            },
            makeKeyboard: { keyboard }
        )
        io.makeDesktop = { _, _, _, _, _ in desktop }
        let timers = timers
        io.makeTimer = {
            let timer = ManualTimer()
            timers.all.append(timer)
            return timer
        }
        let agent = agent
        io.makeAgent = { arguments in
            // A daemon without a test agent never gets here: it starts none.
            let fake = agent ?? FakeAgent()
            fake.onMessage = arguments.onMessage
            return fake
        }
        var options = DaemonOptions()
        options.startsAgent = blocking != nil
        app = DaemonApp(options: options, io: io, environment: environment)
        app.start()
    }

    /// The window in front changes to `app`, as the desktop tells.
    func focus(_ app: String?, window: UInt32 = 1) {
        if let app {
            desktop.events?.windowChanged(ActiveWindow(id: window, appIdentifier: app, isNormal: true))
        }
        desktop.events?.appChanged(app)
    }

    /// A window of the settings app in front; the change itself always reads as normal, as under X11.
    func focusSettings(window: UInt32, isDialog: Bool) {
        desktop.frontWindow = ActiveWindow(id: window, appIdentifier: "gesto-settings", isNormal: !isDialog)
        focus("gesto-settings", window: window)
    }

    /// Writes the settings; the daemon notices through the file, so the caller waits for what it should do.
    func change(_ body: (inout GestoSettings) -> Void) throws {
        let settings = LinuxSettingsFile(directory: directory.appendingPathComponent("config/gesto").path)
        try #require(settings.update(body) != nil)
    }

    private static func installed(_ home: URL) -> URL {
        home.appendingPathComponent(".local/share/gnome-shell/extensions/gesto@paulp143.github.io")
    }

    var installedExtensionMetadata: String? {
        try? String(contentsOf: Self.installed(directory).appendingPathComponent("metadata.json"), encoding: .utf8)
    }

    func shellBecomesReady() {
        desktop.events?.overlayReadinessChanged(OverlayRouter.Readiness(hud: true, trail: true))
    }

    func tearDown() {
        app.stop()
        try? FileManager.default.removeItem(at: directory)
    }
}

/// The seam between the daemon and the machine, and the wiring of `DaemonApp` behind it.
@MainActor
@Suite("Daemon IO")
struct DaemonIOTests {
    /// A key that another program holds is not tried again, and so not reported again, after every lock of the
    /// screen.
    @Test func aRefusedKeyStaysRefusedUntilTheSettingChanges() throws {
        let key = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")))
        let daemon = try Daemon(trigger: key)
        defer { daemon.tearDown() }
        let events = try #require(daemon.desktop.events)
        daemon.desktop.triggerAvailability = .available([.modifiedButtons, .keys])
        events.capabilitiesChanged()
        #expect(daemon.desktop.triggers.last == key)
        events.triggerUnavailable()
        #expect(daemon.desktop.triggers.last == .secondaryButtonDrag)
        for availability in [TriggerAvailability.pending, .available([.modifiedButtons, .keys])] {
            daemon.desktop.triggerAvailability = availability
            events.capabilitiesChanged()
            #expect(daemon.desktop.triggers.last == .secondaryButtonDrag)
        }
    }

    @Test func underGnomeATriggerWithSuperIsNotApplied() throws {
        let trigger = try #require(GestureTrigger(holding: [.command, .option]))
        let daemon = try Daemon(trigger: trigger)
        defer { daemon.tearDown() }
        daemon.desktop.triggerAvailability = .available([.modifiedButtons, .keys])
        try #require(daemon.desktop.events).capabilitiesChanged()
        #expect(daemon.desktop.triggers.last == .secondaryButtonDrag)
        #expect(!daemon.desktop.triggers.contains(trigger))
    }

    @Test func theProbeConnectionAndACancelledStrokeReachTheSource() throws {
        let daemon = try Daemon()
        defer { daemon.tearDown() }
        let events = try #require(daemon.desktop.events)
        events.probeChanged(nil)
        events.keyStrokeCancelled()
        #expect(daemon.source.probes == [nil])
        #expect(daemon.source.cancelledKeyStrokes == 1)
    }

    /// The HUD needs an agent that draws. The press also runs a waiting action, which GNOME Wayland needs without any
    /// drawing target.
    @Test func theProgressIsReportedPerSession() {
        let cases: [(LinuxSession, Bool, progress: Bool)] = [
            (.x11, true, true), (.x11, false, false),
            (.unknown, true, false), (.wayland, true, false),
            (.gnomeWayland, true, true), (.gnomeWayland, false, true),
        ]
        for (session, startsAgent, progress) in cases {
            #expect(DaemonApp.reportsProgress(for: session, startsAgent: startsAgent) == progress)
        }
    }

    @Test func underGnomeTheSourceReportsProgressForTheShell() throws {
        let daemon = try Daemon()
        defer { daemon.tearDown() }
        let arguments = try #require(daemon.source.arguments)
        #expect(arguments.reportsProgress)
    }

    /// A drawing target may draw the HUD and the line, but show no help bar and no menu.
    @Test func aShellWithoutMenusGetsTheStrokeAndNoHelpBar() throws {
        let daemon = try Daemon()
        defer { daemon.tearDown() }
        daemon.desktop.events?.overlayReadinessChanged(OverlayRouter.Readiness(hud: true, trail: true, menus: false))
        daemon.desktop.events?.appChanged("org.gnome.Nautilus")
        #expect(daemon.desktop.styles == 1)
        #expect(daemon.desktop.helpBarLabels.isEmpty)
        daemon.source.press()
        #expect(daemon.desktop.sent.contains(.strokeBegin))
    }

    /// A pause in the middle of a stroke takes the HUD and the line down; nothing would end the stroke afterwards.
    @Test func aPauseInTheMiddleOfAStrokeHidesTheHudAndTheLine() throws {
        let daemon = try Daemon()
        defer { daemon.tearDown() }
        daemon.shellBecomesReady()
        let arguments = try #require(daemon.source.arguments)
        arguments.onStrokeProgress(.pressed)
        arguments.onStrokeProgress(.visible)
        #expect(daemon.desktop.sent.contains(.hudShow))
        #expect(!daemon.desktop.sent.contains(.hudHide))
        daemon.desktop.events?.overlayReply(.togglePause)
        #expect(daemon.desktop.sent.filter { $0 == .hudHide }.count == 1)
        // The stroke is over for the HUD: late progress does not bring it back.
        let shown = daemon.desktop.sent.filter { $0 == .hudShow }.count
        arguments.onStrokeProgress(.directions(Gesture(.left)))
        #expect(daemon.desktop.sent.filter { $0 == .hudShow }.count == shown)
    }

    // MARK: Blocked websites (issue #336)

    private static func blockingSettings(
        enabled: Bool = true, trigger: GestureTrigger = .secondaryButtonDrag
    ) -> GestoSettings {
        var settings = GestoSettings(
            blockedSites: [BlockedSiteEntry(site: BlockedSite(host: "blocked.example")!)],
            linuxSiteBlockingEnabled: enabled
        )
        settings.setGestureTrigger(trigger)
        return settings
    }

    private static let brave = "brave-browser"

    @Test func withoutTheSwitchTheAgentIsNeverAskedForThePage() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings(enabled: false))
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        agent.say(.ready(hud: false, trail: false))
        daemon.focus(Self.brave)
        daemon.focus("org.gnome.Nautilus")
        daemon.focus(Self.brave)
        #expect(agent.pageWatches.isEmpty)
        // A report that nobody asked for changes nothing.
        agent.reportPage("blocked.example", "/")
        #expect(!daemon.source.gesturesBlocked)
        #expect(!daemon.desktop.isTriggerSuspended)
    }

    @Test func withoutAnActiveEntryTheAgentIsNeverAsked() throws {
        var settings = Self.blockingSettings()
        settings = GestoSettings(linuxSiteBlockingEnabled: true)
        let daemon = try Daemon(blocking: settings)
        defer { daemon.tearDown() }
        daemon.focus(Self.brave)
        #expect(try #require(daemon.agent).pageWatches.isEmpty)
    }

    @Test func aBlockedPageGivesBackTheMouseButtonAndTheTriggerKey() throws {
        let key = try #require(TriggerKey(code: 67, label: "F9"))
        let daemon = try Daemon(blocking: Self.blockingSettings(trigger: GestureTrigger(key: key)))
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus("org.gnome.Nautilus")
        #expect(agent.pageWatches.isEmpty)
        daemon.focus(Self.brave)
        #expect(agent.pageWatches == [true, true])
        // The page of the report is unknown or fine: gestures stay.
        agent.reportNone()
        agent.reportPage("fine.example", "/")
        #expect(!daemon.source.gesturesBlocked)
        #expect(!daemon.desktop.isTriggerSuspended)
        // The blocked page: the button passes through and the key goes back to the app.
        agent.reportPage("blocked.example", "/a")
        #expect(daemon.source.gesturesBlocked)
        #expect(daemon.desktop.isTriggerSuspended)
        // Every change of focus allows first.
        daemon.focus(Self.brave, window: 2)
        #expect(!daemon.source.gesturesBlocked)
        #expect(!daemon.desktop.isTriggerSuspended)
        agent.reportPage("blocked.example", "/")
        #expect(daemon.source.gesturesBlocked)
        daemon.focus("org.gnome.Nautilus")
        #expect(!daemon.source.gesturesBlocked)
        #expect(!daemon.desktop.isTriggerSuspended)
        #expect(agent.pageWatches.last == false)
    }

    /// A press that was let through asks without saying that the window changed; a change of focus asks anew.
    @Test func aPressLetThroughOnABlockedPageAsksWithARecheck() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.reportPage("blocked.example", "/")
        let asked = agent.pageWatches.count
        try #require(daemon.source.arguments).onBlockedPress()
        #expect(agent.rechecks == 1)
        #expect(agent.pageWatches.count == asked)
        // Its answer counts: it carries the number of the recheck.
        agent.reportPage("fine.example", "/")
        #expect(!daemon.source.gesturesBlocked)
        daemon.focus(Self.brave, window: 2)
        #expect(agent.pageWatches.count > asked)
        #expect(agent.rechecks == 1)
    }

    @Test func aDialogOfTheSettingsGivesBackTheTriggerUntilItCloses() throws {
        let daemon = try Daemon(blocking: nil)
        defer { daemon.tearDown() }
        daemon.focusSettings(window: 1, isDialog: false)
        #expect(!daemon.source.gesturesBlocked)
        daemon.focusSettings(window: 2, isDialog: true)
        #expect(daemon.source.gesturesBlocked)
        #expect(daemon.desktop.isTriggerSuspended)
        daemon.focusSettings(window: 1, isDialog: false)
        #expect(!daemon.source.gesturesBlocked)
        #expect(!daemon.desktop.isTriggerSuspended)
    }

    /// Without an active window there is no window change, only the app change.
    @Test func theDialogBlockEndsWhenNoWindowIsInFront() throws {
        let daemon = try Daemon(blocking: nil)
        defer { daemon.tearDown() }
        daemon.focusSettings(window: 2, isDialog: true)
        daemon.desktop.frontWindow = nil
        daemon.focus(nil)
        #expect(!daemon.source.gesturesBlocked)
    }

    @Test func aBlockedPageStaysBlockedAfterADialogOfTheSettings() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focusSettings(window: 2, isDialog: true)
        daemon.focus(Self.brave)
        agent.reportPage("blocked.example", "/")
        #expect(daemon.source.gesturesBlocked)
    }

    /// A dialog that opens during a stroke does not cancel it.
    @Test func aDialogDuringAStrokeComesIntoForceAfterIt() throws {
        let daemon = try Daemon(blocking: nil)
        defer { daemon.tearDown() }
        let arguments = try #require(daemon.source.arguments)
        arguments.onStrokeProgress(.pressed)
        daemon.focusSettings(window: 2, isDialog: true)
        #expect(!daemon.source.gesturesBlocked)
        arguments.onStrokeEnd(.gesture(Gesture(.left)))
        #expect(daemon.source.gesturesBlocked)
    }

    @Test func theBlockSurvivesAPauseAndItsResume() throws {
        let key = try #require(TriggerKey(code: 67, label: "F9"))
        let daemon = try Daemon(blocking: Self.blockingSettings(trigger: GestureTrigger(key: key)))
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.reportPage("blocked.example", "/")
        #expect(daemon.source.gesturesBlocked)
        // Pause: the trigger is given back anyway, and the page is still blocked.
        daemon.desktop.events?.overlayReply(.togglePause)
        #expect(daemon.desktop.isTriggerSuspended)
        #expect(daemon.source.gesturesBlocked)
        // Resume: the page in front did not change, so the trigger stays with the app.
        daemon.desktop.events?.overlayReply(.togglePause)
        #expect(daemon.desktop.isTriggerSuspended)
        #expect(daemon.source.gesturesBlocked)
        // And on a page that is not blocked the resume gives the trigger back to Gesto.
        daemon.focus(Self.brave, window: 2)
        #expect(!daemon.desktop.isTriggerSuspended)
    }

    @Test func aPauseOnAPageThatIsNotBlockedStillGivesTheTriggerBackAndResumes() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        daemon.focus(Self.brave)
        daemon.desktop.events?.overlayReply(.togglePause)
        #expect(daemon.desktop.isTriggerSuspended)
        daemon.desktop.events?.overlayReply(.togglePause)
        #expect(!daemon.desktop.isTriggerSuspended)
        #expect(!daemon.source.gesturesBlocked)
    }

    /// A stroke that is running is not cancelled: the block comes into force once it is over.
    @Test func aBlockDuringAStrokeComesIntoForceAfterIt() throws {
        let key = try #require(TriggerKey(code: 67, label: "F9"))
        let daemon = try Daemon(blocking: Self.blockingSettings(trigger: GestureTrigger(key: key)))
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        let arguments = try #require(daemon.source.arguments)
        daemon.focus(Self.brave)
        arguments.onStrokeProgress(.pressed)
        agent.reportPage("blocked.example", "/")
        #expect(!daemon.desktop.isTriggerSuspended)
        #expect(!daemon.source.gesturesBlocked)
        arguments.onStrokeEnd(.gesture(Gesture(.left)))
        #expect(daemon.desktop.isTriggerSuspended)
        #expect(daemon.source.gesturesBlocked)
    }

    /// The gesture of a stroke that was under way when the block came still runs: the stroke is not cancelled.
    @Test func theGestureOfAStrokeUnderWayAtABlockStillRuns() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        daemon.source.press()
        agent.reportPage("blocked.example", "/")
        daemon.source.finish([.left])
        #expect(daemon.source.gesturesBlocked)
        #expect(!daemon.keyboard.strokes.isEmpty)
    }

    /// "Stop" that does not fit into the socket is sent again, or the agent would go on reading pages.
    @Test func aPageWatchThatDidNotGoInIsSentAgain() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.refusals = 2
        daemon.focus("org.gnome.Nautilus")
        #expect(agent.pageWatches.last == true)
        let first = try #require(daemon.timers.pending.first)
        first.fire()
        let second = try #require(daemon.timers.pending.first)
        #expect((second.milliseconds ?? 0) > (first.milliseconds ?? 0))
        second.fire()
        #expect(agent.pageWatches.last == false)
        #expect(agent.sent.last == agent.refused.last, "the same message with the same number")
        #expect(daemon.timers.pending.isEmpty)
    }

    @Test func aPageWatchIsSentAgainFiveTimesAndThenLeft() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.refusals = 100
        daemon.focus("org.gnome.Nautilus")
        var fired = 0
        while let timer = daemon.timers.pending.first, fired < 20 {
            timer.fire()
            fired += 1
        }
        #expect(fired == 5)
        #expect(agent.refused.count == 6)
    }

    /// Only the latest state counts: an older message that waits is not sent after a newer one.
    @Test func aNewerPageWatchReplacesTheOneThatWaits() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.refusals = 1
        daemon.focus("org.gnome.Nautilus")
        daemon.focus(Self.brave, window: 2)
        #expect(daemon.timers.pending.isEmpty)
        #expect(agent.pageWatches.last == true)
    }

    /// The agent answers with the number of the last question it got, so a lost recheck would leave every later
    /// report unheard.
    @Test func aRecheckThatDidNotGoInIsSentAgain() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.reportPage("blocked.example", "/")
        agent.refusals = 1
        try #require(daemon.source.arguments).onBlockedPress()
        #expect(agent.rechecks == 0)
        try #require(daemon.timers.pending.first).fire()
        #expect(agent.rechecks == 1)
    }

    @Test func nothingIsSentAgainToAnAgentThatEnded() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.refusals = 1
        daemon.focus("org.gnome.Nautilus")
        agent.end()
        #expect(daemon.timers.pending.isEmpty)
    }

    // MARK: Gestures that wait for the modifiers

    /// Of several actions that waited only the last may open a menu: the keys of later ones would go into it.
    @Test(arguments: [true, false])
    func onlyTheLastOfTheWaitingActionsOpensAMenu(menuLast: Bool) throws {
        let trigger = try #require(GestureTrigger(button: .middle, modifiers: [.control]))
        let daemon = try Daemon(trigger: trigger)
        defer { daemon.tearDown() }
        daemon.desktop.triggerAvailability = .available([.modifiedButtons, .keys])
        try #require(daemon.desktop.events).capabilitiesChanged()
        daemon.shellBecomesReady()
        daemon.source.finish([.down, .right])
        daemon.source.finish(menuLast ? [.down, .right] : [.left])
        #expect(daemon.desktop.waiting.count == 2)
        for action in daemon.desktop.waiting { action() }
        #expect(daemon.desktop.searchMenuOpenings == (menuLast ? 1 : 0))
    }

    @Test func aLostAgentAllowsAndAFreshOneIsAskedAgain() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.reportPage("blocked.example", "/")
        #expect(daemon.source.gesturesBlocked)
        let asked = agent.pageWatches.count
        agent.end()
        #expect(!daemon.source.gesturesBlocked)
        // Nobody is asked while there is no agent; the restarted one says ready and is asked again.
        agent.say(.ready(hud: false, trail: false))
        #expect(agent.pageWatches.count == asked + 1)
        #expect(agent.pageWatches.last == true)
    }

    @Test func noPageFromTheAgentAfterItLostTheBusAllowsAgain() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.reportPage("blocked.example", "/")
        agent.reportNone()
        #expect(!daemon.source.gesturesBlocked)
        let asked = agent.pageWatches.count
        // Asked again with the next change of focus, not before.
        daemon.focus(Self.brave, window: 2)
        #expect(agent.pageWatches.count == asked + 2)
    }

    @Test func switchingOffInTheSettingsEndsTheWatchAndTheBlock() async throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        agent.reportPage("blocked.example", "/")
        #expect(daemon.source.gesturesBlocked)
        try daemon.change { $0.linuxSiteBlockingEnabled = false }
        #expect(await eventually { !daemon.source.gesturesBlocked })
        #expect(agent.pageWatches.last == false)
    }

    /// A web app can change its page without an event: a press that is let through on a blocked page asks again, and
    /// the new report decides. Nothing is asked without a press, and not while the page is not blocked.
    @Test func aPressOnABlockedPageAsksAgainAndTheNewReportCanLiftTheBlock() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        let arguments = try #require(daemon.source.arguments)
        daemon.focus(Self.brave)
        arguments.onBlockedPress()
        #expect(agent.pageWatches.count == 2, "not blocked yet: nothing is asked for a press")
        agent.reportPage("blocked.example", "/")
        #expect(daemon.source.gesturesBlocked)
        let asked = agent.pageWatches.count
        arguments.onBlockedPress()
        // Asked as a recheck, not as a new question: the window in front did not change.
        #expect(agent.pageWatches.count == asked)
        #expect(agent.rechecks == 1)
        agent.reportPage("fine.example", "/")
        #expect(!daemon.source.gesturesBlocked)
    }

    /// An answer that was on its way when the window changed belongs to the old question and must not block the new
    /// window.
    @Test func anOldAnswerIsNoAnswer() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        let old = agent.lastNumber
        daemon.focus(Self.brave, window: 2)
        #expect(agent.lastNumber > old)
        agent.say(.page(number: old, host: "blocked.example", path: "/"))
        #expect(!daemon.source.gesturesBlocked)
        agent.reportPage("blocked.example", "/")
        #expect(daemon.source.gesturesBlocked)
        // The answer to the question before is dropped now, also when it allows.
        agent.say(.pageNone(number: old))
        #expect(daemon.source.gesturesBlocked)
    }

    @Test func aLateAnswerAfterStopIsNoAnswer() throws {
        let daemon = try Daemon(blocking: Self.blockingSettings())
        defer { daemon.tearDown() }
        let agent = try #require(daemon.agent)
        daemon.focus(Self.brave)
        let asked = agent.lastNumber
        daemon.focus("org.gnome.Nautilus")
        #expect(agent.pageWatches.last == false)
        #expect(agent.lastNumber > asked)
        agent.say(.page(number: asked, host: "blocked.example", path: "/"))
        #expect(!daemon.source.gesturesBlocked)
    }

    @Test func theLogsNameNeitherHostNorPath() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let daemon = try String(contentsOf: root.appendingPathComponent("Sources/GestoLinuxSystem/DaemonApp.swift"), encoding: .utf8)
        // The handling of a report holds the host and the path: nothing in it may log.
        let start = try #require(daemon.range(of: "case .page(let number, let host, let path):"))
        let end = try #require(daemon.range(of: "case .pageNone(let number):", range: start.upperBound..<daemon.endIndex))
        #expect(!daemon[start.lowerBound..<end.upperBound].contains("log("))
        let gate = try String(contentsOf: root.appendingPathComponent("Sources/GestoLinuxKit/PageGate.swift"), encoding: .utf8)
        #expect(!gate.contains("log("))
        #expect(!gate.contains("print("))
    }

    @Test func theSystemUsesEvdevAndTheRealAccessChecks() {
        let io = DaemonIO.system
        let source = io.makeSource(DaemonIO.SourceArguments(
            configuration: LinuxRecognizerSettings.configuration(for: .default, overrideCounts: nil),
            grabsDevices: true, reportsProgress: false, modifierProbeKind: .x11, log: { _ in },
            onStrokeProgress: { _ in }, onStrokeEnd: { _ in }, onTrailTick: {}, onBlockedPress: {}
        ))
        #expect(source is LinuxGestureInputSource)
        #expect(!source.isRunning)
        #expect(io.permission.facts() == SystemAccess.facts())
        #expect(io.makeAccessObserver { _ in } is LinuxPermissionObserver)
        // Only where no virtual keyboard can appear: creating one here would type into a real session.
        if access("/dev/uinput", W_OK) != 0 {
            #expect(throws: UInputError.self) { _ = try io.makeKeyboard() }
        }
    }

    @Test func withoutDevicesAccessIsGrantedWithoutLooking() {
        let io = DaemonIO.withoutDevices(makeSource: { _ in FakeSource() }, makeKeyboard: { FakeKeyboard() })
        #expect(LinuxAccessState(io.permission.facts()) == .granted)
        #expect(!(io.makeAccessObserver { _ in } is LinuxPermissionObserver))
    }

    @Test(arguments: ["/run/user/1000", "/run/user/1000/", "/run//user/1000", "/tmp/../run/user/1000/x", "/run/user"])
    func theLoginRuntimeFolderIsRecognized(path: String) {
        #expect(DaemonIO.isBelowLoginRuntime(path))
        #expect(!DaemonIO.isTestRuntimeDirectory(path))
    }

    @Test func onlyAnExistingFolderOutsideTheLoginRuntimeMayRunTheTestProgram() {
        #expect(DaemonIO.isTestRuntimeDirectory("/tmp"))
        #expect(!DaemonIO.isTestRuntimeDirectory(nil))
        #expect(!DaemonIO.isTestRuntimeDirectory("tmp"))
        #expect(!DaemonIO.isTestRuntimeDirectory("/tmp/gesto-no-such-folder"))
    }

    @Test func theStartRenewsAnOutdatedCopyOfTheExtension() throws {
        let daemon = try Daemon(oldExtension: true)
        defer { daemon.tearDown() }
        #expect(daemon.installedExtensionMetadata == #"{"version-name": "2.0.0"}"#)
    }

    @Test func theStartInstallsNoExtension() throws {
        let daemon = try Daemon()
        defer { daemon.tearDown() }
        #expect(daemon.installedExtensionMetadata == nil)
    }

    @Test func aReadyShellGetsTheStyleExactlyOnce() throws {
        let daemon = try Daemon()
        defer { daemon.tearDown() }
        #expect(daemon.desktop.styles == 0)
        daemon.shellBecomesReady()
        #expect(daemon.desktop.styles == 1)
    }

    @Test func theAgentBeingReadyDoesNotSwitchTheShellOff() throws {
        let daemon = try Daemon()
        defer { daemon.tearDown() }
        daemon.shellBecomesReady()
        daemon.desktop.events?.overlayReply(.ready(hud: false, trail: false))
        daemon.desktop.events?.overlayReply(.ready(hud: true, trail: true))
        #expect(daemon.desktop.styles == 1)
        daemon.source.press()
        #expect(daemon.desktop.sent.contains(.strokeBegin))
    }

    /// The profile is switched before the help bar lists it, and the next gesture uses it.
    @Test func anAppSwitchChangesTheProfileBeforeAnythingUsesIt() throws {
        let daemon = try Daemon()
        defer { daemon.tearDown() }
        daemon.shellBecomesReady()
        daemon.desktop.events?.appChanged("org.gnome.Nautilus")
        #expect(daemon.desktop.helpBarLabels.contains("Properties"))
        daemon.source.press()
        daemon.source.finish([.down, .up])
        let properties = try #require(KeyCombination(key: "i", modifiers: [.control]).flatMap { LinuxKeyStroke($0) })
        #expect(daemon.keyboard.strokes == [properties])
    }
}
#endif
