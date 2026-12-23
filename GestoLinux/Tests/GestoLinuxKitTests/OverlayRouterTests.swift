import GestoAgentProtocol
import Testing
@testable import GestoLinuxKit

@Suite("Overlay router")
struct OverlayRouterTests {
    /// One message of every kind the daemon sends.
    private static let messages: [DaemonToAgent] = [
        .hudShow,
        .hudUpdate(arrows: "↓", label: "Label"),
        .hudHide,
        .hudText("Text", milliseconds: 1000),
        .helpBar(title: "Title", rows: [], seconds: 3),
        .helpBarHide,
        .tray(.running),
        .problem(title: "Title", body: "Body"),
        .strokeBegin,
        .trailPoint,
        .overlayStyle(.default),
        .updateSetting(enabled: true),
        .searchMenuOpen([]),
        .searchMenuClose,
        .launchFiles,
        .functionMenuOpen(id: 1, items: []),
        .functionMenuClose,
        .pageWatch(enabled: true, number: 1), .pageRecheck(number: 2),
    ]

    /// Exhaustive on purpose: a new kind of message does not compile until it has a target here.
    private static func belongsToTheAgent(_ message: DaemonToAgent) -> Bool {
        switch message {
        case .tray, .problem, .updateSetting, .pageWatch, .pageRecheck:
            true
        case .hudShow, .hudUpdate, .hudHide, .hudText, .helpBar, .helpBarHide, .strokeBegin, .trailPoint,
             .overlayStyle, .trailEffects, .searchMenuOpen, .searchMenuClose, .launchFiles, .functionMenuOpen, .functionMenuClose:
            false
        }
    }

    @Test(arguments: messages)
    func everyKindHasATarget(message: DaemonToAgent) {
        let agent = OverlayRouter(drawing: .agent)
        let shell = OverlayRouter(drawing: .shell)
        #expect(agent.target(for: message) == .agent)
        #expect(shell.target(for: message) == (Self.belongsToTheAgent(message) ? .agent : .shell))
    }

    @Test func nothingIsReadyAtTheStart() {
        #expect(OverlayRouter(drawing: .agent).drawing == OverlayRouter.Readiness())
    }

    @Test func theDrawingTargetDecidesTheReadiness() {
        var router = OverlayRouter(drawing: .agent)
        router.setReadiness(.init(hud: true, trail: true), for: .agent)
        #expect(router.drawing == .init(hud: true, trail: true))
        router.setReadiness(.init(), for: .shell)
        #expect(router.drawing == .init(hud: true, trail: true))
    }

    /// The agent cannot draw under Wayland; that must not switch off what the shell draws.
    @Test func anAgentThatCannotDrawLeavesAReadyShellOn() {
        var router = OverlayRouter(drawing: .shell)
        router.setReadiness(.init(hud: true, trail: true), for: .shell)
        router.setReadiness(.init(), for: .agent)
        #expect(router.drawing == .init(hud: true, trail: true))
    }

    /// The answer says whether the overlay style has to be sent: only when the drawing target can draw.
    @Test func onlyAReadyDrawingTargetAsksForTheStyle() {
        var router = OverlayRouter(drawing: .shell)
        let answers = [
            router.setReadiness(.init(), for: .agent),
            router.setReadiness(.init(hud: true, trail: true), for: .shell),
            router.setReadiness(.init(hud: true, trail: true), for: .agent),
            router.setReadiness(.init(), for: .shell),
        ]
        #expect(answers == [false, true, false, false])
    }

    /// A restarted agent reports ready again and knows nothing yet.
    @Test func aRestartedDrawingTargetAsksForTheStyleAgain() {
        var router = OverlayRouter(drawing: .agent)
        let first = router.setReadiness(.init(hud: true), for: .agent)
        let restarted = router.setReadiness(.init(hud: true), for: .agent)
        #expect(first)
        #expect(restarted)
    }
}
