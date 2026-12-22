import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

@MainActor
@Suite("Overlay presenters")
struct OverlayPresentersTests {
    private final class Sent {
        var messages: [DaemonToAgent] = []
    }

    private static func hud(_ sent: Sent, label: String? = "Rückgängig") -> StrokeHudPresenter {
        let presenter = StrokeHudPresenter(send: { sent.messages.append($0) }, label: { _ in label })
        presenter.isEnabled = true
        return presenter
    }

    private static func helpBar(_ sent: Sent) -> HelpBarPresenter {
        let presenter = HelpBarPresenter(send: { sent.messages.append($0) })
        presenter.isEnabled = true
        return presenter
    }

    private static func globalCatalog() -> ProfileCatalog {
        ProfileCatalog.load([], global: LinuxActionMap.defaults).catalog
    }

    // MARK: HUD

    @Test func hudShowOnlyOnVisible() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.handle(.pressed)
        #expect(sent.messages == [.strokeBegin])
        hud.handle(.visible)
        hud.handle(.visible)
        #expect(sent.messages == [.strokeBegin, .hudShow])
    }

    @Test func directionsBeforeVisibleShowsFirst() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.handle(.pressed)
        hud.handle(.directions(Gesture(.up, .left)))
        #expect(sent.messages == [.strokeBegin, .hudShow, .hudUpdate(arrows: "↑←", label: "Rückgängig")])
        hud.handle(.directions(Gesture(.up, .left, .down)))
        #expect(sent.messages.count == 4)
    }

    @Test func directionsWithoutAnActionSendAnEmptyLabel() {
        let sent = Sent()
        let hud = Self.hud(sent, label: nil)
        hud.handle(.pressed)
        hud.handle(.directions(Gesture(.right)))
        #expect(sent.messages.last == .hudUpdate(arrows: "→", label: ""))
    }

    @Test func endHidesOnlyWhenVisible() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.handle(.pressed)
        hud.strokeEnded(.withoutGesture)
        #expect(sent.messages == [.strokeBegin])
        hud.handle(.pressed)
        hud.handle(.visible)
        hud.strokeEnded(.gesture(Gesture(.left)))
        #expect(sent.messages == [.strokeBegin, .strokeBegin, .hudShow, .hudHide])
        hud.strokeEnded(.withoutGesture)
        #expect(sent.messages.count == 4)
    }

    /// The hops of progress and stroke end are separate tasks; a late `.directions` must not bring the
    /// HUD back after the stroke ended (review of task 32).
    @Test func lateProgressAfterEndIsIgnored() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.handle(.pressed)
        hud.handle(.visible)
        hud.strokeEnded(.gesture(Gesture(.left)))
        hud.handle(.directions(Gesture(.left)))
        hud.handle(.visible)
        #expect(sent.messages == [.strokeBegin, .hudShow, .hudHide])
    }

    @Test func disabledPresenterSendsNothing() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.isEnabled = false
        hud.handle(.pressed)
        hud.handle(.visible)
        hud.handle(.directions(Gesture(.up)))
        hud.strokeEnded(.withoutGesture)
        #expect(sent.messages.isEmpty)
    }

    @Test func pressedHidesAShownHelpBarOnly() {
        let sent = Sent()
        let hud = Self.hud(sent)
        let helpBar = Self.helpBar(sent)
        hud.helpBar = helpBar
        hud.handle(.pressed)
        #expect(sent.messages == [.strokeBegin], "no help bar shown, nothing to hide")
        helpBar.appActivated(nil, status: .running, settings: .default, catalog: Self.globalCatalog())
        #expect(helpBar.isShown)
        sent.messages.removeAll()
        hud.handle(.pressed)
        #expect(sent.messages == [.helpBarHide, .strokeBegin])
        #expect(!helpBar.isShown)
        hud.handle(.pressed)
        #expect(sent.messages == [.helpBarHide, .strokeBegin, .strokeBegin])
    }

    // MARK: Help bar

    @Test func helpBarShowsGlobalBindingsWithTheConfiguredDuration() throws {
        let sent = Sent()
        var settings = GestoSettings.default
        settings.setHelpBarDuration(seconds: 7)
        Self.helpBar(sent).appActivated(nil, status: .running, settings: settings, catalog: Self.globalCatalog())
        guard case .helpBar(let title, let rows, let seconds)? = sent.messages.first else {
            Issue.record("no help bar message: \(sent.messages)")
            return
        }
        #expect(title == "Gesten")
        #expect(seconds == 7)
        #expect(!rows.isEmpty)
    }

    @Test func helpBarRowsAreLimited() {
        let sent = Sent()
        Self.helpBar(sent).appActivated(nil, status: .running, settings: .default, catalog: Self.globalCatalog())
        guard case .helpBar(_, let rows, _)? = sent.messages.first else {
            Issue.record("no help bar message")
            return
        }
        #expect(rows.count == HelpBarPresenter.rowLimit)
    }

    @Test func helpBarListsTheProfileFirst() throws {
        let catalog = try ProfileCatalog.load(LinuxProfilesTests.files(), global: LinuxActionMap.defaults).catalog
        let sent = Sent()
        Self.helpBar(sent).appActivated("Firefox", status: .running, settings: .default, catalog: catalog)
        guard case .helpBar(let title, let rows, _)? = sent.messages.first else {
            Issue.record("no help bar message")
            return
        }
        #expect(title == "Gesten · Firefox")
        #expect(rows.first == HelpBarRow(arrows: "↑←", label: "Previous Tab"))
    }

    @Test func helpBarHidesForTheSettingsWindow() {
        let sent = Sent()
        let helpBar = Self.helpBar(sent)
        helpBar.appActivated("xterm", status: .running, settings: .default, catalog: Self.globalCatalog())
        #expect(helpBar.isShown)
        helpBar.appActivated(LinuxAppIdentity.settingsAppIdentifier, status: .running, settings: .default, catalog: Self.globalCatalog())
        #expect(!helpBar.isShown)
        #expect(sent.messages.last == .helpBarHide)
    }

    @Test(arguments: [GestureInputStatus.paused, .permissionMissing, .unavailable, .inactive])
    func helpBarIgnoredWhenNotRunning(status: GestureInputStatus) {
        let sent = Sent()
        Self.helpBar(sent).appActivated(nil, status: status, settings: .default, catalog: Self.globalCatalog())
        #expect(sent.messages.isEmpty)
    }

    @Test func helpBarIgnoredWhenTurnedOffInTheSettings() {
        let sent = Sent()
        var settings = GestoSettings.default
        settings.showsHelpBarOnActivation = false
        Self.helpBar(sent).appActivated(nil, status: .running, settings: settings, catalog: Self.globalCatalog())
        #expect(sent.messages.isEmpty)
    }

    @Test func disabledHelpBarSendsNothing() {
        let sent = Sent()
        let helpBar = Self.helpBar(sent)
        helpBar.isEnabled = false
        helpBar.appActivated(nil, status: .running, settings: .default, catalog: Self.globalCatalog())
        helpBar.hide()
        #expect(sent.messages.isEmpty)
        #expect(!helpBar.isShown)
    }

    // MARK: Trail (issue #177)

    @Test func pressingSendsStrokeBegin() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.handle(.pressed)
        #expect(sent.messages == [.strokeBegin])
    }

    @Test func nothingIsSentForAPressWhileDisabled() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.isEnabled = false
        hud.handle(.pressed)
        #expect(sent.messages.isEmpty)
    }

    @Test func trailMovedNeedsAVisibleStrokeAndAnEnabledTrail() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.isTrailEnabled = true
        hud.trailMoved()
        #expect(sent.messages.isEmpty)
        hud.handle(.pressed)
        hud.trailMoved()
        #expect(sent.messages == [.strokeBegin])
        hud.handle(.visible)
        hud.trailMoved()
        #expect(sent.messages == [.strokeBegin, .hudShow, .trailPoint])
    }

    @Test func trailMovedIsSilentWithTheTrailOff() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.handle(.pressed)
        hud.handle(.visible)
        sent.messages.removeAll()
        hud.trailMoved()
        #expect(sent.messages.isEmpty)
    }

    /// A foreign key interrupts a visible key or modifier stroke: the engine reports exactly one end and the HUD
    /// is hidden with it, also at the later release of the trigger.
    @Test(arguments: [true, false])
    func aForeignKeyEndsTheStrokeAndHidesTheHud(usesModifierTrigger: Bool) throws {
        let trigger = usesModifierTrigger
            ? try #require(GestureTrigger(holding: [.control, .option]))
            : GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")))
        let down: TriggerKeyInput = usesModifierTrigger
            ? .modifiersChanged([.control, .option])
            : .keyDown(code: 67, modifiers: [], isRepeat: false)
        let up: TriggerKeyInput = usesModifierTrigger ? .modifiersChanged([]) : .keyUp(code: 67)
        let held: PointerModifiers = usesModifierTrigger ? [.control, .option] : []
        let sent = Sent()
        let hud = Self.hud(sent)
        var engine = KeyStrokeEngine(tracker: StrokeTracker(trigger: trigger))
        var ends: [StrokeEnd] = []

        #expect(engine.handle(down, timestamp: 0) == nil)
        hud.handle(.pressed)
        let motion = InputEvent(type: EventType.rel, code: EventCode.relY, value: 60, seconds: 1, microseconds: 0)
        _ = engine.observe([motion, .synReport(seconds: 1, microseconds: 0)])
        let progress = engine.takeProgress()
        hud.handle(try #require(progress))
        for input in [TriggerKeyInput.keyDown(code: 20, modifiers: held, isRepeat: false), up] {
            if let end = engine.handle(input, timestamp: 2) {
                ends.append(end)
                hud.strokeEnded(end)
            }
        }

        #expect(ends == [.withoutGesture])
        #expect(sent.messages.last == .hudHide)
        #expect(sent.messages.filter { $0 == .hudHide }.count == 1)
    }

    @Test func aLateTrailTickAfterTheStrokeEndedIsDropped() {
        let sent = Sent()
        let hud = Self.hud(sent)
        hud.isTrailEnabled = true
        hud.handle(.pressed)
        hud.handle(.visible)
        hud.strokeEnded(.withoutGesture)
        sent.messages.removeAll()
        hud.trailMoved()
        #expect(sent.messages.isEmpty)
    }
}
