import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Overlay style for the agent (issue #177)")
struct OverlayStyleTests {
    // MARK: OverlayStyleMessage(settings)

    @Test func theDefaultSettingsGiveTheDefaultMessage() {
        #expect(OverlayStyleMessage(.default) == .default)
    }

    @Test func everyFieldIsMapped() {
        var settings = GestoSettings(hudPosition: .pointer, helpBarPosition: .screen(RelativePoint(x: 250, y: 100)))
        settings.setTrailWidth(7)
        settings.setTrailColor(.rgb(0xFF8800))
        let message = OverlayStyleMessage(settings)
        #expect(message.hud == .pointer)
        #expect(message.helpBar == .screen(xPermille: 250, yPermille: 100))
        #expect(message.trailWidth == 7)
        #expect(message.trailColor == 0xFF8800)
    }

    @Test func theAccentColorHasNoNumber() {
        #expect(OverlayStyleMessage(GestoSettings()).trailColor == nil)
    }

    // MARK: AgentOverlayLayout

    private let workArea = DeviceRect(x: 0, y: 0, width: 1440, height: 900)

    @Test func layoutMatchesTheCorePlacementAtScaleOne() {
        let origin = AgentOverlayLayout.origin(
            anchor: .screen(xPermille: 500, yPermille: 1000), width: 200, height: 60, pointer: nil, workArea: workArea, scale: 1
        )
        #expect(origin == (620, 816))
    }

    @Test func layoutScalesMarginAndPointerOffsetForHiDPI() {
        let doubled = DeviceRect(x: 0, y: 0, width: 2880, height: 1800)
        let topLeft = AgentOverlayLayout.origin(
            anchor: .screen(xPermille: 0, yPermille: 0), width: 400, height: 120, pointer: nil, workArea: doubled, scale: 2
        )
        #expect(topLeft == (48, 48))
        let atPointer = AgentOverlayLayout.origin(
            anchor: .pointer, width: 400, height: 120, pointer: (x: 100, y: 100), workArea: doubled, scale: 2
        )
        #expect(atPointer == (148, 148))
    }

    @Test func aScaleBelowOneCountsAsOne() {
        let origin = AgentOverlayLayout.origin(
            anchor: .pointer, width: 200, height: 60, pointer: (x: 100, y: 100), workArea: workArea, scale: 0
        )
        #expect(origin == (124, 124))
    }

    @Test func layoutOnASecondMonitorIsOffset() {
        let monitor = DeviceRect(x: 1440, y: 0, width: 1920, height: 1080)
        let origin = AgentOverlayLayout.origin(
            anchor: .screen(xPermille: 500, yPermille: 1000), width: 200, height: 60, pointer: nil, workArea: monitor, scale: 1
        )
        #expect(origin == (1440 + 860, 996))
    }

    @Test func positionMapsTheAnchor() {
        #expect(AgentOverlayLayout.position(.pointer) == .pointer)
        #expect(AgentOverlayLayout.position(.screen(xPermille: 250, yPermille: 100)) == .screen(RelativePoint(x: 250, y: 100)))
    }

    @Test func theDefaultTrailColorIsTheGnomeBlue() {
        #expect(AgentOverlayLayout.defaultTrailColor == 0x3584E4)
    }

    // MARK: LinuxRecognizerSettings

    @Test func pixelsBecomeFourCountsEach() {
        #expect(LinuxRecognizerSettings.configuration(for: .default, overrideCounts: nil).minimumSegmentLength == 80)
        #expect(LinuxRecognizerSettings.configuration(for: GestoSettings(directionTolerance: 5), overrideCounts: nil).minimumSegmentLength == 20)
        #expect(LinuxRecognizerSettings.configuration(for: GestoSettings(directionTolerance: 80), overrideCounts: nil).minimumSegmentLength == 320)
    }

    @Test func theCommandLineOverrideWins() {
        let settings = GestoSettings(directionTolerance: 40)
        #expect(LinuxRecognizerSettings.configuration(for: settings, overrideCounts: 60).minimumSegmentLength == 60)
    }

    // MARK: TrailTickThrottle

    @Test func theFirstTickIsAlwaysEmitted() {
        var throttle = TrailTickThrottle()
        let tick1 = throttle.shouldEmit(at: 100)
        #expect(tick1)
    }

    @Test func ticksCloserThanSixteenMillisecondsAreDropped() {
        var throttle = TrailTickThrottle()
        let tick2 = throttle.shouldEmit(at: 100)
        #expect(tick2)
        let tick3 = throttle.shouldEmit(at: 100.008)
        #expect(!tick3)
        let tick4 = throttle.shouldEmit(at: 100.015)
        #expect(!tick4)
        let tick5 = throttle.shouldEmit(at: 100.016)
        #expect(tick5)
        let tick6 = throttle.shouldEmit(at: 100.020)
        #expect(!tick6)
        let tick7 = throttle.shouldEmit(at: 100.033)
        #expect(tick7)
    }

    @Test func resetMakesTheNextTickEmit() {
        var throttle = TrailTickThrottle()
        let tick8 = throttle.shouldEmit(at: 5)
        #expect(tick8)
        let tick9 = throttle.shouldEmit(at: 5.001)
        #expect(!tick9)
        throttle.reset()
        let tick10 = throttle.shouldEmit(at: 5.002)
        #expect(tick10)
    }

    @Test func aClockGoingBackwardsEmitsAgain() {
        var throttle = TrailTickThrottle()
        let tick11 = throttle.shouldEmit(at: 200)
        #expect(tick11)
        let tick12 = throttle.shouldEmit(at: 50)
        #expect(tick12)
        let tick13 = throttle.shouldEmit(at: 50.005)
        #expect(!tick13)
    }

    // MARK: OverlayStylePresenter

    @MainActor private final class Sink {
        var sent: [DaemonToAgent] = []
    }

    @MainActor @Test func theStyleIsSentOncePerChange() {
        let sink = Sink()
        let presenter = OverlayStylePresenter(send: { sink.sent.append($0) })
        presenter.isEnabled = true
        presenter.apply(.default)
        presenter.apply(.default)
        let defaults: [DaemonToAgent] = [.overlayStyle(.default), .trailEffects(TrailEffectsMessage(.default))]
        #expect(sink.sent == defaults)
        var changed = GestoSettings.default
        changed.setTrailWidth(9)
        presenter.apply(changed)
        presenter.apply(changed)
        // Only what changed is sent again.
        #expect(sink.sent == defaults + [.overlayStyle(OverlayStyleMessage(changed))])
        changed.trailEffects.showsGlow = true
        presenter.apply(changed)
        #expect(sink.sent.count == 4)
        #expect(sink.sent.last == .trailEffects(TrailEffectsMessage(changed)))
    }

    @MainActor @Test func nothingIsSentWhileDisabledAndTheLatestStyleFollowsOnReady() {
        let sink = Sink()
        let presenter = OverlayStylePresenter(send: { sink.sent.append($0) })
        var changed = GestoSettings.default
        changed.hudPosition = .pointer
        presenter.apply(changed)
        #expect(sink.sent.isEmpty)
        presenter.agentReady()
        #expect(sink.sent.isEmpty)
        presenter.isEnabled = true
        presenter.agentReady()
        #expect(sink.sent == [.overlayStyle(OverlayStyleMessage(changed)), .trailEffects(TrailEffectsMessage(changed))])
    }

    @MainActor @Test func aRestartedAgentGetsTheStyleAgain() {
        let sink = Sink()
        let presenter = OverlayStylePresenter(send: { sink.sent.append($0) })
        presenter.isEnabled = true
        presenter.apply(.default)
        presenter.agentReady()
        let pair: [DaemonToAgent] = [.overlayStyle(.default), .trailEffects(TrailEffectsMessage(.default))]
        #expect(sink.sent == pair + pair)
    }

    @MainActor @Test func readyWithoutAnyStyleSendsTheDefault() {
        let sink = Sink()
        let presenter = OverlayStylePresenter(send: { sink.sent.append($0) })
        presenter.isEnabled = true
        presenter.agentReady()
        #expect(sink.sent == [.overlayStyle(.default), .trailEffects(TrailEffectsMessage(.default))])
    }
}
