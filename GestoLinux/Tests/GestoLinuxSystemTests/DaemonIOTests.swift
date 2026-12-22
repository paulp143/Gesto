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
    func activeWindow() -> ActiveWindow? { nil }
    func keyboardLayout() -> DesktopKeyboardLayout? { nil }
    func modifiersHeld(_ completion: @escaping @MainActor (Bool) -> Void) { completion(false) }
    var triggerAvailability: TriggerAvailability = .available([])
    private(set) var triggers: [GestureTrigger] = []
    func sendOverlay(_ message: DaemonToAgent) { sent.append(message) }
    func useTrigger(_ trigger: GestureTrigger) { triggers.append(trigger) }
    func suspendTrigger() {}
    func resumeTrigger() {}
    func strokePressed() {}
    func whenReleased(_ modifiers: PointerModifiers, _ action: @escaping @MainActor () -> Void) {}
    func replayTriggerKey() -> Bool { false }

    var styles: Int {
        sent.filter { if case .overlayStyle = $0 { true } else { false } }.count
    }

    var helpBarLabels: [String] {
        sent.reversed().lazy.compactMap { if case .helpBar(_, let rows, _) = $0 { rows.map(\.label) } else { nil } }.first ?? []
    }
}

/// The real `DaemonApp` on a GNOME Wayland session with everything that touches the machine replaced.
@MainActor
private struct Daemon {
    let directory: URL
    let source = FakeSource()
    let keyboard = FakeKeyboard()
    let desktop = RecordingDesktop()
    let app: DaemonApp

    /// `oldExtension`: a copy of the extension in the home folder that an earlier version installed.
    init(oldExtension: Bool = false, trigger: GestureTrigger? = nil) throws {
        var template = Array("/tmp/gesto-daemon-XXXXXX".utf8CString)
        directory = URL(fileURLWithPath: String(cString: try #require(mkdtemp(&template))))
        if let trigger {
            let settings = LinuxSettingsFile(directory: directory.appendingPathComponent("config/gesto").path)
            try #require(settings.update { $0.setGestureTrigger(trigger) } != nil)
        }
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
        var options = DaemonOptions()
        options.startsAgent = false
        app = DaemonApp(options: options, io: io, environment: environment)
        app.start()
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

    @Test func theSystemUsesEvdevAndTheRealAccessChecks() {
        let io = DaemonIO.system
        let source = io.makeSource(DaemonIO.SourceArguments(
            configuration: LinuxRecognizerSettings.configuration(for: .default, overrideCounts: nil),
            grabsDevices: true, reportsProgress: false, modifierProbeKind: .x11, log: { _ in },
            onStrokeProgress: { _ in }, onStrokeEnd: { _ in }, onTrailTick: {}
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
