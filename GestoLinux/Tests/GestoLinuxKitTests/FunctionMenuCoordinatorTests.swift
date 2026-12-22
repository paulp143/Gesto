import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

/// Records what the coordinator sends, performs and logs (issue #322).
@MainActor
private final class FunctionRecorder {
    var sent: [DaemonToAgent] = []
    var performed: [CustomAction] = []
    var logs: [String] = []
    var active: ActiveWindow? = ActiveWindow(id: 10, appIdentifier: "code")
    var modifiersHeld = false
    /// `true`: the modifier query is only answered by `answerModifierQueries`, as a backend that has to ask does.
    var delaysModifierAnswer = false
    private(set) var waiting: [@MainActor (Bool) -> Void] = []

    func queryModifiers(_ completion: @escaping @MainActor (Bool) -> Void) {
        if delaysModifierAnswer {
            waiting.append(completion)
        } else {
            completion(modifiersHeld)
        }
    }

    func answerModifierQueries() {
        let answers = waiting
        waiting = []
        for answer in answers { answer(modifiersHeld) }
    }
}

@MainActor
private func makeCoordinator(_ recorder: FunctionRecorder, enabled: Bool = true) -> FunctionMenuCoordinator {
    let coordinator = FunctionMenuCoordinator(
        send: { recorder.sent.append($0) },
        activeWindow: { recorder.active },
        modifiersHeld: { recorder.queryModifiers($0) },
        perform: { recorder.performed.append($0) },
        log: { recorder.logs.append($0) }
    )
    coordinator.isEnabled = enabled
    return coordinator
}

private func entry(_ title: String, _ key: Character) -> FunctionMenuEntry {
    FunctionMenuEntry(title: title, icon: "envelope", keys: KeyCombination(key: key, modifiers: [.control])!)
}

private func profile(_ entries: [FunctionMenuEntry]) -> ActionProfile {
    ActionProfile(bundleIdentifier: "code", source: "code.json", bindings: ActionBindings(), menu: entries)
}

private let reply = entry("Reply", "r")
private let archive = entry("Archive", "a")

@MainActor
@Suite("Function menu coordinator")
struct FunctionMenuCoordinatorTests {
    private func openedID(_ recorder: FunctionRecorder) -> Int? {
        for message in recorder.sent {
            if case .functionMenuOpen(let id, _) = message { return id }
        }
        return nil
    }

    @Test func disabledLogsAndSendsNothing() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder, enabled: false)
        coordinator.requestOpen(profile: profile([reply]))
        #expect(recorder.sent.isEmpty)
        #expect(recorder.logs == ["function menu needs an overlay"])
        #expect(coordinator.state == .idle)
    }

    @Test func noContentSendsNothing() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: nil)
        coordinator.requestOpen(profile: profile([]))
        #expect(recorder.sent.isEmpty)
        #expect(coordinator.state == .idle)
    }

    @Test func opensWithIncrementingID() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply, archive]))
        coordinator.requestOpen(profile: profile([reply, archive]))
        let ids = recorder.sent.compactMap { message -> Int? in
            if case .functionMenuOpen(let id, _) = message { return id }
            return nil
        }
        #expect(ids.count == 2)
        #expect(ids[1] == ids[0] + 1)
        #expect(coordinator.state == .open(id: ids[1], source: 10))
    }

    @Test func staleIDIsIgnored() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        let current = openedID(recorder) ?? -1
        coordinator.chosen(menuID: current + 100, index: 0)
        #expect(recorder.performed.isEmpty)
        #expect(recorder.logs.last == "function menu: choice ignored")
        #expect(coordinator.state != .idle)
    }

    @Test func badIndexIsIgnored() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        coordinator.chosen(menuID: openedID(recorder) ?? -1, index: 5)
        #expect(recorder.performed.isEmpty)
        #expect(recorder.logs.last == "function menu: choice ignored")
    }

    @Test func choiceSendsShortcutWhenSourceStillActive() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply, archive]))
        coordinator.chosen(menuID: openedID(recorder) ?? -1, index: 1)
        #expect(recorder.performed == [archive.action])
        #expect(coordinator.state == .idle)
        // A choice leaves a trace in the log: only numbers, never the title or the keys of the entry.
        #expect(recorder.logs.last == "function menu: shortcut handed to the keyboard")
    }

    @Test func windowChangeShowsHintAndSendsNothing() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        recorder.active = ActiveWindow(id: 99, appIdentifier: "firefox")
        coordinator.chosen(menuID: openedID(recorder) ?? -1, index: 0)
        #expect(recorder.performed.isEmpty)
        #expect(recorder.sent.last == .hudText(LinuxFunctionMenu.windowChangedHint, milliseconds: LinuxFunctionMenu.hintMilliseconds))
        #expect(coordinator.state == .idle)
        #expect(recorder.logs.last == "function menu: the window changed, nothing sent")
    }

    /// With no window in focus at the moment of the answer (the shell reported "none" while its menu closed) the choice
    /// is dropped, and the log says that there was no window, which tells that case from a window that changed.
    @Test func noWindowInFocusAtTheAnswerIsLoggedAsSuch() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        recorder.active = nil
        coordinator.chosen(menuID: openedID(recorder) ?? -1, index: 0)
        #expect(recorder.performed.isEmpty)
        #expect(recorder.logs.last == "function menu: no window in focus, nothing sent")
    }

    @Test func heldModifiersShowHintAndSendNothing() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        recorder.modifiersHeld = true
        coordinator.chosen(menuID: openedID(recorder) ?? -1, index: 0)
        #expect(recorder.performed.isEmpty)
        #expect(recorder.sent.last == .hudText(LinuxFunctionMenu.releaseModifiersHint, milliseconds: LinuxFunctionMenu.hintMilliseconds))
        #expect(recorder.logs.last == "function menu: modifiers held, nothing sent")
    }

    /// Opens the menu and chooses its first row while the modifier query is still unanswered.
    private func chooseWithDelayedAnswer(_ recorder: FunctionRecorder) -> FunctionMenuCoordinator {
        let coordinator = makeCoordinator(recorder)
        recorder.delaysModifierAnswer = true
        coordinator.requestOpen(profile: profile([reply]))
        coordinator.chosen(menuID: openedID(recorder) ?? -1, index: 0)
        return coordinator
    }

    @Test func aDelayedAnswerSendsTheShortcutOnceItArrives() {
        let recorder = FunctionRecorder()
        let coordinator = chooseWithDelayedAnswer(recorder)
        #expect(recorder.performed.isEmpty)
        recorder.answerModifierQueries()
        #expect(recorder.performed == [reply.action])
        #expect(coordinator.state == .idle)
    }

    @Test func aWindowChangeBeforeTheAnswerSendsNothing() {
        let recorder = FunctionRecorder()
        // Kept in a variable: the pending answer holds the coordinator only weakly.
        let coordinator = chooseWithDelayedAnswer(recorder)
        recorder.active = ActiveWindow(id: 99, appIdentifier: "firefox")
        recorder.answerModifierQueries()
        #expect(coordinator.state == .idle)
        #expect(recorder.performed.isEmpty)
        #expect(recorder.sent.last == .hudText(LinuxFunctionMenu.windowChangedHint, milliseconds: LinuxFunctionMenu.hintMilliseconds))
    }

    @Test func aNewStrokeBeforeTheAnswerSendsNothing() {
        let recorder = FunctionRecorder()
        let coordinator = chooseWithDelayedAnswer(recorder)
        coordinator.strokePressed()
        recorder.answerModifierQueries()
        #expect(recorder.performed.isEmpty)
        #expect(recorder.logs.last == "function menu: something newer happened, choice dropped")
    }

    @Test func aStopBeforeTheAnswerSendsNothing() {
        let recorder = FunctionRecorder()
        let coordinator = chooseWithDelayedAnswer(recorder)
        coordinator.stop()
        recorder.answerModifierQueries()
        #expect(recorder.performed.isEmpty)
    }

    @Test func aNewMenuBeforeTheAnswerDropsTheOldChoice() {
        let recorder = FunctionRecorder()
        let coordinator = chooseWithDelayedAnswer(recorder)
        coordinator.requestOpen(profile: profile([archive]))
        recorder.answerModifierQueries()
        #expect(recorder.performed.isEmpty)
        #expect(coordinator.state != .idle)
    }

    @Test func aSecondAnswerDoesNotSendTheShortcutAgain() throws {
        let recorder = FunctionRecorder()
        let coordinator = chooseWithDelayedAnswer(recorder)
        let answer = try #require(recorder.waiting.first)
        answer(false)
        answer(false)
        #expect(recorder.performed == [reply.action])
        #expect(coordinator.state == .idle)
    }

    /// Deliberate: an app switch does not drop a pending choice, because closing a menu can report focus changes by
    /// itself. The window as it is after the answer decides.
    @Test func leavingTheAppAndComingBackBeforeTheAnswerStillSends() {
        let recorder = FunctionRecorder()
        let coordinator = chooseWithDelayedAnswer(recorder)
        let source = recorder.active
        recorder.active = ActiveWindow(id: 99, appIdentifier: "firefox")
        coordinator.appSwitched()
        recorder.active = source
        coordinator.appSwitched()
        recorder.answerModifierQueries()
        #expect(recorder.performed == [reply.action])
    }

    @Test func appSwitchClosesOpenMenu() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        coordinator.appSwitched()
        #expect(recorder.sent.last == .functionMenuClose)
        #expect(coordinator.state == .idle)
    }

    @Test func strokePressedForgetsMenu() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        coordinator.strokePressed()
        #expect(coordinator.state == .idle)
        #expect(!recorder.sent.contains(.functionMenuClose))
    }

    @Test func stopClosesOpenMenu() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        coordinator.stop()
        #expect(recorder.sent.last == .functionMenuClose)
        #expect(coordinator.state == .idle)
    }

    @Test func logNeverContainsTitles() {
        let recorder = FunctionRecorder()
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        coordinator.chosen(menuID: openedID(recorder) ?? -1, index: 0)
        #expect(recorder.logs.allSatisfy { !$0.contains("Reply") })
    }

    @Test func unknownSourceWindowOpensNothing() {
        // Without a window the choice could never be sent, so the menu must not open (review finding).
        let recorder = FunctionRecorder()
        recorder.active = nil
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        #expect(recorder.sent.isEmpty)
        #expect(coordinator.state == .idle)
    }

    @Test func specialWindowOpensNothing() {
        // Desktop, dock and dialogs are not normal windows: the shortcut would go to them (security review L3).
        let recorder = FunctionRecorder()
        recorder.active = ActiveWindow(id: 10, appIdentifier: "desktop", isNormal: false)
        let coordinator = makeCoordinator(recorder)
        coordinator.requestOpen(profile: profile([reply]))
        #expect(recorder.sent.isEmpty)
        #expect(coordinator.state == .idle)
    }
}
