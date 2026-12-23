#if os(Linux)
import Foundation
import Glibc
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit
import Testing
@testable import GestoLinuxSystem

@MainActor
private final class Events {
    var all: [String] = []
    /// Probe connections handed over; the test owns them.
    var probes: [Int32] = []
    var inputs: [TriggerKeyInput] = []
    var replies: [AgentToDaemon] = []
    var readiness: [OverlayRouter.Readiness] = []

    var handlers: DesktopEvents {
        DesktopEvents(
            appChanged: { self.all.append("app:\($0 ?? "none")") },
            windowChanged: { self.all.append("window:\($0.id)") },
            layoutChanged: { self.all.append("layout") },
            keyInput: {
                self.all.append("key")
                self.inputs.append($0)
            },
            capabilitiesChanged: { self.all.append("capabilities") },
            triggerUnavailable: { self.all.append("trigger unavailable") },
            probeChanged: {
                if let descriptor = $0 { self.probes.append(descriptor) } else { self.all.append("probe gone") }
            },
            keyStrokeCancelled: { self.all.append("key stroke cancelled") },
            sessionEnded: { self.all.append("session ended") },
            overlayReply: {
                self.all.append("overlay reply")
                self.replies.append($0)
            },
            overlayReadinessChanged: { self.readiness.append($0) }
        )
    }

    /// Only what the focus reports cause.
    var focus: [String] { all.filter { $0.hasPrefix("app:") || $0.hasPrefix("window:") } }
}

@MainActor
private final class FakeTimer: LinuxOneShotTimer {
    private(set) var milliseconds: Int?
    private(set) var isCancelled = false
    private var action: (@MainActor () -> Void)?

    func schedule(afterMilliseconds: Int, _ action: @escaping @MainActor () -> Void) {
        milliseconds = afterMilliseconds
        self.action = action
    }

    func cancel() {
        isCancelled = true
        action = nil
    }

    func fire() {
        let pending = action
        action = nil
        pending?()
    }
}

@MainActor
private final class Timers {
    var all: [FakeTimer] = []
}

/// A GNOME desktop with a fake compositor and, on request, a connected extension.
@MainActor
private struct Setup {
    let compositor: FakeCompositor
    let desktop: GnomeDesktop
    let events = Events()
    let timers = Timers()
    let logs = LogLines()

    init(
        profiles: Set<String> = [], dumpsIdentifiers: Bool = false, extensionInstalled: Bool = true,
        display: String? = nil
    ) throws {
        compositor = try FakeCompositor()
        var environment = compositor.environment
        if let display { environment["WAYLAND_DISPLAY"] = display }
        let timers = timers
        let logs = logs
        desktop = GnomeDesktop(
            environment: environment,
            log: { logs.append($0) },
            dumpsIdentifiers: dumpsIdentifiers,
            hasProfile: { profiles.contains($0) },
            isExtensionInstalled: { extensionInstalled },
            makeTimer: {
                let timer = FakeTimer()
                timers.all.append(timer)
                return timer
            }
        )
        desktop.start(events.handlers)
    }

    var socket: String { compositor.directory + "/gesto-shell.sock" }

    func connect() async throws -> ShellClient {
        let client = try ShellClient(path: socket)
        let changes = events.all.filter { $0 == "capabilities" }.count
        client.hello(.main)
        #expect(await client.receives("shell-welcome\t1"))
        #expect(await eventually { events.all.filter { $0 == "capabilities" }.count > changes })
        #expect(desktop.triggerAvailability == .available([.modifiedButtons, .keys]))
        return client
    }

    func tearDown() {
        desktop.stop()
        compositor.tearDown()
    }
}

private func window(_ id: UInt32, _ wmClass: String, instance: String = "", normal: Bool = true) -> ShellToDaemon {
    .focus(ShellWindow(id: id, isNormal: normal, wmClass: wmClass, instance: instance, sandboxAppID: "", gtkAppID: ""))
}

@MainActor
private extension ShellClient {
    func report(_ message: ShellToDaemon) {
        send(ShellWireFormat.encode(message))
    }
}

/// The GNOME Wayland desktop, fed by the extension's messages over its real socket.
@MainActor
@Suite("GNOME desktop")
struct GnomeDesktopTests {
    @Test func focusBecomesTheActiveWindowAndTheAppOnce() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        client.report(window(5, "Code"))
        client.report(window(5, "Code"))
        client.report(window(6, "Code", normal: false))
        client.report(window(7, "gedit"))
        #expect(await eventually { setup.events.focus.count == 5 })
        #expect(setup.events.focus == ["window:5", "app:Code", "window:6", "window:7", "app:gedit"])
        #expect(setup.desktop.activeWindow() == ActiveWindow(id: 7, appIdentifier: "gedit", isNormal: true))
        client.report(.focusNone)
        client.report(.focusNone)
        #expect(await eventually { setup.desktop.activeWindow() == nil })
        client.report(window(7, "gedit"))
        #expect(await eventually { setup.events.focus.count == 8 })
        #expect(setup.events.focus.suffix(3) == ["app:none", "window:7", "app:gedit"])
    }

    @Test func theIdentifierWithAProfileWins() async throws {
        let setup = try Setup(profiles: ["code-instance"])
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        client.report(window(5, "Code", instance: "code-instance"))
        #expect(await eventually { setup.desktop.activeWindow()?.appIdentifier == "code-instance" })
    }

    @Test func aWindowThatNamesItsClassLaterChangesTheAppWithoutANewWindow() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        client.report(window(5, ""))
        client.report(window(5, "Code"))
        #expect(await eventually { setup.events.focus.count == 2 })
        #expect(setup.events.focus == ["window:5", "app:Code"])
    }

    @Test func theLayoutOfTheShellIsTheLayout() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        #expect(setup.desktop.keyboardLayout() == nil)
        let client = try await setup.connect()
        defer { client.disconnect() }
        client.report(.layout(name: "de", variant: "nodeadkeys"))
        #expect(await eventually { setup.events.all.contains("layout") })
        #expect(setup.desktop.keyboardLayout() == DesktopKeyboardLayout(names: ["de"], variant: "nodeadkeys"))
        client.report(.layout(name: "", variant: ""))
        #expect(await eventually { setup.desktop.keyboardLayout() == nil })
    }

    /// Locking the screen disables the extension; the daemon stays.
    @Test func aDisconnectedExtensionLeavesNothingBehindAndTheDaemonRunning() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        #expect(setup.desktop.triggerAvailability == .pending)
        let client = try await setup.connect()
        client.report(window(5, "Code"))
        client.report(.layout(name: "de", variant: ""))
        #expect(await eventually { setup.events.all.contains("layout") })
        var answers: [Bool] = []
        setup.desktop.modifiersHeld { answers.append($0) }
        client.disconnect()
        #expect(await eventually { setup.desktop.triggerAvailability == .pending })
        #expect(answers == [true])
        #expect(setup.events.focus.last == "app:none")
        #expect(setup.desktop.activeWindow() == nil)
        #expect(setup.desktop.keyboardLayout() == nil)
        #expect(setup.events.all.filter { $0 == "capabilities" }.count == 2)
        #expect(setup.events.all.filter { $0 == "layout" }.count == 2)
        #expect(!setup.events.all.contains("session ended"))
        let back = try await setup.connect()
        back.disconnect()
    }

    /// A start and a locked screen report no problem; only a missing extension does.
    @Test func withoutAConnectionOnlyAMissingExtensionCountsAsNothingAvailable() throws {
        let installed = try Setup()
        defer { installed.tearDown() }
        #expect(installed.desktop.triggerAvailability == .pending)
        let missing = try Setup(extensionInstalled: false)
        defer { missing.tearDown() }
        #expect(missing.desktop.triggerAvailability == .available([]))
    }

    /// Only a connected extension draws and shows menus.
    @Test func theShellDrawsAndShowsMenusWhileItIsConnected() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        client.disconnect()
        #expect(await eventually { setup.desktop.triggerAvailability == .pending })
        // Once for the connection and once for its loss.
        #expect(setup.events.readiness.count == 2)
        #expect(setup.events.readiness == [OverlayRouter.Readiness(hud: true, trail: true, menus: true), OverlayRouter.Readiness()])
    }

    @Test func theChoiceOfAShellMenuReachesTheDaemonAsTheAgentWouldSendIt() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        client.report(.functionMenuChoose(menuID: 4, row: 2))
        #expect(await eventually { !setup.events.replies.isEmpty })
        #expect(setup.events.replies == [.functionMenuChoose(id: 4, index: 2)])
    }

    /// The search menu messages of the agent are turned into the ones of the extension, which only shows the menu and
    /// has none of the search logic of its own.
    @Test func theSearchMenuRunsThroughTheExtension() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        let items = [
            SearchMenuItem(title: "Example", kind: .web(urlTemplate: "https://example.org/?q=%s")),
            SearchMenuItem(title: "Files", kind: .files),
        ]
        setup.desktop.sendOverlay(.searchMenuOpen(items))
        #expect(await client.receives("selection-read\t1"))
        client.report(.selection(id: 1, text: PrivateText("gesto")))
        #expect(await client.receives("search-menu-show\t1\tExample\tFiles"))
        client.report(.searchMenuChoose(id: 1, row: 0))
        #expect(await client.receives("open-uri\thttps://example.org/?q=gesto"))

        setup.desktop.sendOverlay(.searchMenuOpen(items))
        client.report(.selection(id: 3, text: PrivateText("gesto")))
        client.report(.searchMenuChoose(id: 3, row: 1))
        #expect(await eventually { !setup.events.replies.isEmpty })
        #expect(setup.events.replies == [.searchFiles(query: "gesto")])

        setup.desktop.sendOverlay(.searchMenuOpen(items))
        setup.desktop.strokePressed()
        #expect(await client.receives("search-menu-hide"))

        client.report(.uriLaunchFailed)
        #expect(await client.receives("hud-text\t\(LinuxSearchMenu.openFailedHint)\t\(LinuxSearchMenu.hintMilliseconds)"))
    }

    @Test func aCompositorThatWasNotThereAtTheStartIsTriedAgainWithTheExtension() async throws {
        let setup = try Setup(display: "late-wayland")
        defer { setup.tearDown() }
        let listening = try #require(UnixDomainSocket.listenAtomically(path: setup.compositor.directory + "/late-wayland"))
        defer { _ = close(listening) }
        let client = try await setup.connect()
        defer { client.disconnect() }
        var accepted: Int32?
        #expect(await eventually {
            accepted = accepted ?? UnixDomainSocket.accept(listening: listening)
            return accepted != nil
        })
        _ = close(try #require(accepted))
        #expect(await eventually { setup.events.all.contains("session ended") })
    }

    @Test func modifierQueriesAskOverTheMainConnection() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        var answers: [Bool] = []
        setup.desktop.modifiersHeld { answers.append($0) }
        #expect(await client.receives("modifiers-query\t1\t0"))
        #expect(setup.timers.all.first?.milliseconds == 300)
        client.report(.modifiersMatch(id: 1, matches: true))
        #expect(await eventually { answers == [false] })
        #expect(setup.timers.all.first?.isCancelled == true)

        setup.desktop.modifiersHeld { answers.append($0) }
        #expect(await client.receives("modifiers-query\t2\t0"))
        // An answer to an older question, or a second one, changes nothing.
        client.report(.modifiersMatch(id: 1, matches: true))
        client.report(.modifiersMatch(id: 2, matches: false))
        #expect(await eventually { answers == [false, true] })
    }

    @Test func aModifierQueryIsAnsweredExactlyOnceAlsoWithoutAReply() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        var answers: [Bool] = []
        setup.desktop.modifiersHeld { answers.append($0) }
        #expect(answers == [true])

        let client = try await setup.connect()
        defer { client.disconnect() }
        setup.desktop.modifiersHeld { answers.append($0) }
        setup.timers.all.last?.fire()
        #expect(answers == [true, true])
        client.report(.modifiersMatch(id: 1, matches: true))

        setup.desktop.modifiersHeld { answers.append($0) }
        setup.desktop.stop()
        #expect(answers == [true, true, true])
        setup.timers.all.last?.fire()
        setup.desktop.stop()
        #expect(answers == [true, true, true])
    }

    /// Nothing runs that would have to wait for a release without knowing that the modifiers are up.
    @Test func nothingRunsWithoutKnowingThatTheModifiersAreUp() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        var released = 0
        setup.desktop.whenReleased([.option]) { released += 1 }
        #expect(released == 0)

        let client = try await setup.connect()
        setup.desktop.whenReleased([.option]) { released += 1 }
        #expect(await client.receives("modifiers-wait\t1\t4"))
        #expect(setup.timers.all.last?.milliseconds == 10_000)
        #expect(released == 0)
        client.report(.modifiersReleased(id: 7))
        client.report(.modifiersReleased(id: 1))
        client.report(.modifiersReleased(id: 1))
        #expect(await eventually { released == 1 })
        #expect(setup.timers.all.last?.isCancelled == true)

        // A lost extension drops the action for good.
        setup.desktop.whenReleased([.option]) { released += 1 }
        client.disconnect()
        #expect(await eventually { setup.desktop.triggerAvailability == .pending })
        setup.desktop.strokePressed()
        #expect(released == 1)
    }

    /// A new press neither runs nor drops the waiting action: a modifier is still held, and the extension holds the
    /// grab of the new stroke, which would swallow its keys.
    @Test func aNewPressRunsNothingAndKeepsTheWaitingAction() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        var released = 0
        setup.desktop.whenReleased([.control, .option]) { released += 1 }
        #expect(await client.receives("modifiers-wait\t1\t6"))
        setup.desktop.strokePressed()
        #expect(await client.receives("modifiers-wait-cancel\t1"))
        setup.desktop.strokePressed()
        // Neither the answer to the old wait nor a focus report runs it.
        client.report(.modifiersReleased(id: 1))
        client.report(.focusNone)
        client.report(window(5, "Code"))
        #expect(await eventually { setup.events.focus.count >= 1 })
        #expect(released == 0)
    }

    /// The stroke that the new press started ends, with a gesture or without: the extension is asked again.
    @Test func theEndOfTheNextStrokeWaitsAgainAlsoWithoutAGesture() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        var released = 0
        setup.desktop.whenReleased([.option]) { released += 1 }
        #expect(await client.receives("modifiers-wait\t1\t4"))
        setup.desktop.strokePressed()
        #expect(await client.receives("modifiers-wait-cancel\t1"))
        setup.desktop.strokeEnded()
        #expect(await client.receives("modifiers-wait\t2\t4"))
        client.report(.modifiersReleased(id: 2))
        #expect(await eventually { released == 1 })
    }

    @Test func theActionsOfSeveralGesturesRunInTheirOrderAfterTheRelease() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        var order: [String] = []
        setup.desktop.whenReleased([.option]) { order.append("first") }
        #expect(await client.receives("modifiers-wait\t1\t4"))
        setup.desktop.strokePressed()
        setup.desktop.whenReleased([.option]) { order.append("second") }
        setup.desktop.strokeEnded()
        #expect(order.isEmpty, "nothing runs while the modifier is held")
        #expect(await client.receives("modifiers-wait\t2\t4"))
        client.report(.modifiersReleased(id: 2))
        #expect(await eventually { order == ["first", "second"] })
    }

    @Test func theEndOfAStrokeWithNothingWaitingAsksNothing() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        setup.desktop.strokePressed()
        setup.desktop.strokeEnded()
        setup.desktop.modifiersHeld { _ in }
        // The next line is the question: nothing was sent before it.
        #expect(await client.receives("modifiers-query\t1\t0"))
    }

    @Test(arguments: ["disconnect", "stop", "another trigger", "pause", "time limit"])
    func theWaitingActionsOfSeveralGesturesAreDropped(reason: String) async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        var released = 0
        setup.desktop.whenReleased([.option]) { released += 1 }
        #expect(await client.receives("modifiers-wait\t1\t4"))
        setup.desktop.strokePressed()
        var current = client
        switch reason {
        case "disconnect":
            client.disconnect()
            #expect(await eventually { setup.desktop.triggerAvailability == .pending })
            current = try await setup.connect()
        case "stop":
            setup.desktop.stop()
            setup.desktop.start(setup.events.handlers)
            current = try await setup.connect()
        case "another trigger": setup.desktop.useTrigger(try #require(GestureTrigger(button: .middle, modifiers: [.control])))
        case "pause": setup.desktop.suspendTrigger()
        default: setup.timers.all.last?.fire()
        }
        defer { current.disconnect() }
        setup.desktop.strokeEnded()
        // A later action is released: a dropped one must not run with it.
        var later = 0
        setup.desktop.whenReleased([.option]) { later += 1 }
        #expect(await current.receives("modifiers-wait\t2\t4"))
        current.report(.modifiersReleased(id: 2))
        #expect(await eventually { later == 1 })
        #expect(released == 0)
    }

    /// A failure in the extension ends its wait without an answer: nothing stays queued. With a mouse button as the
    /// trigger no key is watched, so the trigger stays as it is.
    @Test func aFailureOfTheExtensionDropsAnOpenWaitWithoutGivingUpTheTrigger() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        var released = 0
        setup.desktop.whenReleased([.option]) { released += 1 }
        #expect(await client.receives("modifiers-wait\t1\t4"))
        client.report(.triggerUnavailable)
        #expect(await client.receives("modifiers-wait-cancel\t1"))
        var later = 0
        setup.desktop.whenReleased([.option]) { later += 1 }
        #expect(await client.receives("modifiers-wait\t2\t4"))
        client.report(.modifiersReleased(id: 2))
        #expect(await eventually { later == 1 })
        #expect(released == 0)
        #expect(!setup.events.all.contains("trigger unavailable"))
    }

    /// Whatever ends the wait, the extension is told to release its grab.
    @Test(arguments: ["pause", "timeout", "stop"])
    func aDroppedWaitReleasesTheGrabOfTheExtension(reason: String) async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        var released = 0
        setup.desktop.whenReleased([.option]) { released += 1 }
        #expect(await client.receives("modifiers-wait\t1\t4"))
        switch reason {
        case "pause": setup.desktop.suspendTrigger()
        case "timeout": setup.timers.all.last?.fire()
        default: setup.desktop.stop()
        }
        #expect(await client.receives("modifiers-wait-cancel\t1"))
        setup.desktop.strokePressed()
        #expect(released == 0)
    }

    /// A shortcut meant for one window must not arrive in another that got the focus while the modifiers were held.
    @Test(arguments: ["another window", "no window"])
    func aChangeOfTheWindowDropsAWaitingAction(change: String) async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        client.report(window(5, "Code"))
        #expect(await eventually { setup.events.focus.count == 2 })
        var released = 0
        setup.desktop.whenReleased([.option]) { released += 1 }
        #expect(await client.receives("modifiers-wait\t1\t4"))
        // The same window again is no change.
        client.report(window(5, "Code"))
        client.report(change == "no window" ? .focusNone : window(7, "gedit"))
        #expect(await client.receives("modifiers-wait-cancel\t1"))
        client.report(.modifiersReleased(id: 1))
        client.report(window(8, "Brave"))
        #expect(await eventually { setup.events.focus.contains("window:8") })
        setup.desktop.strokePressed()
        #expect(released == 0)
    }

    @Test func theProbeConnectionGoesToTheInputSource() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        let probe = try ShellClient(path: setup.socket)
        defer { probe.disconnect() }
        probe.hello(.probe)
        #expect(await eventually { setup.events.probes.count == 1 })
        _ = close(try #require(setup.events.probes.first))
        client.disconnect()
        #expect(await eventually { setup.events.all.contains("probe gone") })
    }

    private static let keyTrigger = GestureTrigger(key: TriggerKey(code: 67, label: "F9")!, modifiers: [.control])

    private static func watchLine(_ watch: ShellTriggerWatch) throws -> String {
        String(try #require(ShellWireFormat.encode(.triggerWatch(watch))).dropLast())
    }

    @Test func theExtensionWatchesKeyAndModifierTriggersExceptDuringAPause() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        setup.desktop.useTrigger(Self.keyTrigger)
        let client = try await setup.connect()
        defer { client.disconnect() }
        setup.desktop.useTrigger(Self.keyTrigger)
        #expect(await client.receives(try Self.watchLine(.key(code: 67, mask: 2))))
        setup.desktop.suspendTrigger()
        #expect(await client.receives(try Self.watchLine(.off)))
        setup.desktop.useTrigger(try #require(GestureTrigger(holding: [.control, .option])))
        setup.desktop.resumeTrigger()
        #expect(await client.receives(try Self.watchLine(.modifiers(mask: 6))))
        #expect(!setup.desktop.replayTriggerKey())
        setup.desktop.useTrigger(Self.keyTrigger)
        #expect(setup.desktop.replayTriggerKey())
        #expect(await client.receives("trigger-replay"))
    }

    @Test func pressAndReleaseBecomeTheInputsOfX11() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        setup.desktop.useTrigger(Self.keyTrigger)
        client.report(.triggerUp)
        client.report(.triggerDown)
        client.report(.triggerDown)
        client.report(.triggerUp)
        #expect(await eventually { setup.events.inputs.count == 2 })
        setup.desktop.useTrigger(try #require(GestureTrigger(holding: [.option])))
        client.report(.triggerDown)
        client.report(.triggerUp)
        #expect(await eventually { setup.events.inputs.count == 4 })
        #expect(setup.events.inputs == [
            .keyDown(code: 67, modifiers: [.control], isRepeat: false), .keyUp(code: 67),
            .modifiersChanged([.option]), .modifiersChanged([]),
        ])
        #expect(!setup.events.all.contains("key stroke cancelled"))
    }

    /// The release of a held key never arrives then, so the stroke must not run an action.
    @Test(arguments: ["disconnect", "pause", "limit", "another trigger"])
    func aHeldTriggerWhoseReleaseCannotArriveEndsWithoutAGesture(reason: String) async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        setup.desktop.useTrigger(Self.keyTrigger)
        client.report(.triggerDown)
        #expect(await eventually { setup.events.inputs.count == 1 })
        switch reason {
        case "disconnect": client.disconnect()
        case "pause": setup.desktop.suspendTrigger()
        case "limit":
            #expect(setup.timers.all.last?.milliseconds == 10_000)
            setup.timers.all.last?.fire()
        default: setup.desktop.useTrigger(.secondaryButtonDrag)
        }
        #expect(await eventually { setup.events.all.filter { $0 == "key stroke cancelled" }.count == 1 })
        if reason != "disconnect" {
            client.report(.triggerUp)
            client.report(window(5, "Code"))
            #expect(await eventually { setup.events.focus.count == 2 })
        }
        #expect(setup.events.inputs.count == 1)
    }

    @Test func aTakenKeyIsReportedOnlyWhileOneIsWatched() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        client.report(.triggerUnavailable)
        // Only after the first report was handled.
        client.report(window(5, "Code"))
        #expect(await eventually { setup.events.focus.count == 2 })
        setup.desktop.useTrigger(Self.keyTrigger)
        client.report(.triggerUnavailable)
        #expect(await eventually { setup.events.all.contains("trigger unavailable") })
        #expect(setup.events.all.filter { $0 == "trigger unavailable" }.count == 1)
    }

    @Test func drawingMessagesGoToTheExtension() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        setup.desktop.sendOverlay(.hudShow)
        #expect(await client.receives("hud-show"))
    }

    @Test func theEndOfTheWaylandSessionEndsTheDaemon() async throws {
        let setup = try Setup()
        defer { setup.tearDown() }
        #expect(await setup.compositor.acceptClient())
        #expect(!setup.events.all.contains("session ended"))
        setup.compositor.endSession()
        #expect(await eventually { setup.events.all.contains("session ended") })
    }

    @Test func printingTheActiveAppShowsIdentifiersOnly() async throws {
        let setup = try Setup(dumpsIdentifiers: true)
        defer { setup.tearDown() }
        let client = try await setup.connect()
        defer { client.disconnect() }
        client.report(window(5, "Code", instance: "code"))
        #expect(await eventually { setup.events.focus.count == 2 })
        #expect(setup.logs.all == ["active window: wm_class=Code instance=code sandbox= gtk="])
    }
}
#endif
