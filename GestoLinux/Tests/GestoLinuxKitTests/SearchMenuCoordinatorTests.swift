import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

/// A timer that keeps its action and runs it on command.
@MainActor
private final class FakeTimer: LinuxOneShotTimer {
    private(set) var scheduled: [Int] = []
    private(set) var cancelCount = 0
    private var action: (@MainActor () -> Void)?

    var isWaiting: Bool { action != nil }

    func schedule(afterMilliseconds: Int, _ action: @escaping @MainActor () -> Void) {
        scheduled.append(afterMilliseconds)
        self.action = action
    }

    func cancel() {
        cancelCount += 1
        action = nil
    }

    func fire() {
        let pending = action
        action = nil
        pending?()
    }
}

@MainActor
private final class Harness {
    static let sourceID: UInt32 = 10
    static let filesID: UInt32 = 20
    static let source = ActiveWindow(id: sourceID, appIdentifier: "gedit")
    static let files = ActiveWindow(id: filesID, appIdentifier: "org.gnome.Nautilus")

    let timer = FakeTimer()
    var sent: [DaemonToAgent] = []
    var logs: [String] = []
    var typed: [[LinuxKeyStroke]] = []
    var active: ActiveWindow? = Harness.source
    var typingSucceeds = true
    var modifiersHeld = false
    /// `true`: the modifier query is only answered by `answerModifierQueries`, as a backend that has to ask does.
    var delaysModifierAnswer = false
    private(set) var unansweredQueries: [@MainActor (Bool) -> Void] = []
    let coordinator: SearchMenuCoordinator

    init() {
        let timer = timer
        // The closures capture the harness through a box, because `self` is not complete before `coordinator` is.
        let box = Box()
        coordinator = SearchMenuCoordinator(
            send: { box.harness?.sent.append($0) },
            activeWindow: { box.harness?.active },
            type: { strokes in
                box.harness?.typed.append(strokes)
                return box.harness?.typingSucceeds ?? false
            },
            modifiersHeld: { completion in
                if let harness = box.harness {
                    harness.queryModifiers(completion)
                } else {
                    completion(true)
                }
            },
            timer: timer,
            log: { box.harness?.logs.append($0) }
        )
        box.harness = self
        coordinator.isEnabled = true
        coordinator.textLayout = .us
    }

    @MainActor final class Box { weak var harness: Harness? }

    func queryModifiers(_ completion: @escaping @MainActor (Bool) -> Void) {
        if delaysModifierAnswer {
            unansweredQueries.append(completion)
        } else {
            completion(modifiersHeld)
        }
    }

    func answerModifierQueries() {
        let answers = unansweredQueries
        unansweredQueries = []
        for answer in answers { answer(modifiersHeld) }
    }

    /// A settled Files window whose modifier query is still unanswered.
    func settleWithDelayedAnswer() {
        delaysModifierAnswer = true
        requestFiles()
        active = Harness.files
        coordinator.activeWindowChanged(Harness.files)
        timer.fire()
    }

    /// Opens the menu and chooses „Dateien" with `query`; the Files window was requested afterwards.
    func requestFiles(_ query: String = "hello") {
        coordinator.requestOpen(.default)
        coordinator.filesRequested(query: query)
    }

    var hints: [String] {
        sent.compactMap { if case .hudText(let text, _) = $0 { text } else { nil } }
    }
}

@MainActor
@Suite("SearchMenuCoordinator")
struct SearchMenuCoordinatorTests {
    // MARK: Opening

    @Test func disabledDoesNothingButLog() {
        let harness = Harness()
        harness.coordinator.isEnabled = false
        harness.coordinator.requestOpen(.default)
        #expect(harness.sent.isEmpty)
        #expect(harness.coordinator.state == .idle)
        #expect(harness.logs == ["search menu needs the X11 overlay"])
    }

    @Test func openSendsTheRowsAndRemembersTheSourceWindow() {
        let harness = Harness()
        harness.coordinator.requestOpen(.default)
        #expect(harness.sent == [.searchMenuOpen(LinuxSearchMenu.items(for: .default))])
        #expect(harness.coordinator.state == .menuRequested(source: Harness.sourceID))
    }

    @Test func withoutRowsNothingOpens() {
        let harness = Harness()
        var settings = GestoSettings.default
        for entry in settings.searchMenuEntries { settings.setSearchMenuEntry(id: entry.id, enabled: false) }
        harness.coordinator.requestOpen(settings)
        #expect(harness.sent.isEmpty)
        #expect(harness.coordinator.state == .idle)
    }

    @Test func aNewRequestReplacesAWaitingFilesRequest() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.requestOpen(.default)
        #expect(harness.coordinator.state == .menuRequested(source: Harness.sourceID))
        #expect(!harness.timer.isWaiting)
        #expect(harness.hints.isEmpty)
    }

    @Test func aNewRequestReplacesASettlingRequest() {
        let harness = Harness()
        harness.requestFiles()
        harness.active = Harness.files
        harness.coordinator.activeWindowChanged(Harness.files)
        #expect(harness.coordinator.state == .settling(window: Harness.filesID))
        harness.coordinator.requestOpen(.default)
        #expect(harness.coordinator.state == .menuRequested(source: Harness.filesID))
        #expect(!harness.timer.isWaiting)
        harness.timer.fire()
        #expect(harness.typed.isEmpty)
        #expect(harness.hints.isEmpty)
    }

    @Test func aSecondOpenWhileTheMenuIsOpenTakesTheNewSourceWindow() {
        let harness = Harness()
        harness.coordinator.requestOpen(.default)
        harness.active = ActiveWindow(id: 15, appIdentifier: "firefox")
        harness.coordinator.requestOpen(.default)
        #expect(harness.coordinator.state == .menuRequested(source: 15))
        harness.coordinator.filesRequested(query: "hello")
        #expect(harness.coordinator.state == .waitingForFiles(source: 15))
    }

    @Test func strokePressedClosesTheRequestSilentlyWhileTheMenuIsOpen() {
        let harness = Harness()
        harness.coordinator.requestOpen(.default)
        harness.sent = []
        harness.coordinator.strokePressed()
        #expect(harness.coordinator.state == .idle)
        #expect(harness.sent.isEmpty)
    }

    @Test func appSwitchClosesTheMenu() {
        let harness = Harness()
        harness.coordinator.requestOpen(.default)
        harness.sent = []
        harness.coordinator.appSwitched()
        #expect(harness.sent == [.searchMenuClose])
        #expect(harness.coordinator.state == .idle)
    }

    @Test func appSwitchIsExpectedWhileAFilesWindowIsAwaited() {
        let harness = Harness()
        harness.requestFiles()
        harness.sent = []
        harness.coordinator.appSwitched()
        #expect(harness.sent.isEmpty)
        #expect(harness.coordinator.state == .waitingForFiles(source: Harness.sourceID))
    }

    @Test func stopClosesFromEveryStateExceptIdle() {
        for prepare in [
            { (harness: Harness) in harness.coordinator.requestOpen(.default) },
            { (harness: Harness) in harness.requestFiles() },
            { (harness: Harness) in
                harness.requestFiles()
                harness.coordinator.activeWindowChanged(Harness.files)
            },
        ] {
            let harness = Harness()
            prepare(harness)
            harness.sent = []
            harness.coordinator.stop()
            #expect(harness.sent == [.searchMenuClose])
            #expect(harness.coordinator.state == .idle)
            #expect(!harness.timer.isWaiting)
        }
        let idle = Harness()
        idle.coordinator.stop()
        #expect(idle.sent.isEmpty)
    }

    // MARK: Files request

    @Test func filesRequestStartsAFilesWindowAndWaits() {
        let harness = Harness()
        harness.requestFiles()
        #expect(harness.sent.last == .launchFiles)
        #expect(harness.coordinator.state == .waitingForFiles(source: Harness.sourceID))
        #expect(harness.timer.scheduled == [SearchMenuCoordinator.activationDeadlineMilliseconds])
    }

    @Test func aFilesRequestWithoutAMenuIsIgnored() {
        let harness = Harness()
        harness.coordinator.filesRequested(query: "hello")
        #expect(harness.sent.isEmpty)
        #expect(harness.coordinator.state == .idle)
        #expect(harness.logs == ["search: files request ignored"])
    }

    @Test func aMenuWithoutAKnownSourceWindowRefusesFiles() {
        let harness = Harness()
        harness.active = nil
        harness.requestFiles()
        #expect(harness.sent.last != .launchFiles)
        #expect(harness.coordinator.state == .idle)
    }

    @Test func aChangedActiveWindowRefusesFilesWithAHint() {
        let harness = Harness()
        harness.coordinator.requestOpen(.default)
        harness.active = ActiveWindow(id: 99, appIdentifier: "firefox")
        harness.coordinator.filesRequested(query: "hello")
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(harness.coordinator.state == .idle)
    }

    @Test func anEmptyQueryIsRefusedWithoutAHint() {
        let harness = Harness()
        harness.requestFiles("   \n ")
        #expect(harness.sent.last != .launchFiles)
        #expect(harness.hints.isEmpty)
        #expect(harness.coordinator.state == .idle)
    }

    @Test func anUnknownLayoutRefusesFilesWithAHint() {
        let harness = Harness()
        harness.coordinator.textLayout = nil
        harness.requestFiles()
        #expect(harness.hints == [LinuxSearchMenu.notTypableHint])
        #expect(harness.coordinator.state == .idle)
    }

    @Test func anUntypableTextRefusesFilesWithAHint() {
        let harness = Harness()
        harness.requestFiles("café")
        #expect(harness.hints == [LinuxSearchMenu.notTypableHint])
        #expect(harness.coordinator.state == .idle)
    }

    @Test func launchFailureEndsTheRequestWithAHint() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.filesLaunchFailed()
        #expect(harness.hints == [LinuxSearchMenu.openFailedHint])
        #expect(harness.coordinator.state == .idle)
        #expect(!harness.timer.isWaiting)
    }

    @Test func launchFailureOutsideTheWaitIsIgnored() {
        let harness = Harness()
        harness.coordinator.filesLaunchFailed()
        #expect(harness.sent.isEmpty)
    }

    // MARK: Waiting, settling, typing

    @Test func theFilesWindowIsTypedIntoAfterItSettled() throws {
        let harness = Harness()
        harness.requestFiles("Hi")
        harness.active = Harness.files
        harness.coordinator.activeWindowChanged(Harness.files)
        #expect(harness.coordinator.state == .settling(window: Harness.filesID))
        #expect(harness.timer.scheduled.last == SearchMenuCoordinator.settleMilliseconds)
        #expect(harness.typed.isEmpty)
        harness.timer.fire()
        let strokes = try #require(harness.typed.first)
        let ctrlF = LinuxKeyStroke(key: 33, modifiers: [LinuxKeyCode.leftCtrl])
        #expect(strokes == [ctrlF] + (LinuxTextTyping.strokes(for: "Hi", layout: .us) ?? []))
        #expect(harness.coordinator.state == .idle)
        #expect(harness.logs.last == "search: typed into Files")
        #expect(harness.hints.isEmpty)
    }

    @Test func theTypedTextIsTheNormalizedQuery() throws {
        let harness = Harness()
        harness.requestFiles("  a \n b ")
        harness.active = Harness.files
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.timer.fire()
        let strokes = try #require(harness.typed.first)
        #expect(Array(strokes.dropFirst()) == LinuxTextTyping.strokes(for: "a b", layout: .us))
    }

    @Test func theSourceWindowBecomingActiveAgainIsIgnored() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(Harness.source)
        #expect(harness.coordinator.state == .waitingForFiles(source: Harness.sourceID))
        #expect(harness.hints.isEmpty)
    }

    @Test func anotherAppBecomingActiveCancelsWithAHint() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(ActiveWindow(id: 30, appIdentifier: "firefox"))
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(harness.coordinator.state == .idle)
        #expect(!harness.timer.isWaiting)
        #expect(harness.typed.isEmpty)
    }

    @Test func aNautilusWindowThatIsTheSourceIsNotAccepted() {
        let harness = Harness()
        harness.active = ActiveWindow(id: Harness.sourceID, appIdentifier: "org.gnome.Nautilus")
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(ActiveWindow(id: Harness.sourceID, appIdentifier: "org.gnome.Nautilus"))
        #expect(harness.coordinator.state == .waitingForFiles(source: Harness.sourceID))
    }

    @Test func theDeadlineCancelsWithAHintAndNothingIsTypedLater() {
        let harness = Harness()
        harness.requestFiles()
        harness.timer.fire()
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(harness.coordinator.state == .idle)
        harness.coordinator.activeWindowChanged(Harness.files)
        #expect(harness.coordinator.state == .idle)
        #expect(harness.typed.isEmpty)
    }

    @Test func aWindowChangeWhileSettlingCancels() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.coordinator.activeWindowChanged(ActiveWindow(id: 40, appIdentifier: "firefox"))
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(!harness.timer.isWaiting)
        #expect(harness.typed.isEmpty)
    }

    @Test func theSameWindowAgainWhileSettlingIsIgnored() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.coordinator.activeWindowChanged(Harness.files)
        #expect(harness.coordinator.state == .settling(window: Harness.filesID))
    }

    @Test func aFreshCheckThatDisagreesCancelsInsteadOfTyping() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.active = ActiveWindow(id: 50, appIdentifier: "firefox")
        harness.timer.fire()
        #expect(harness.typed.isEmpty)
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(harness.coordinator.state == .idle)
    }

    @Test func aFreshCheckWithoutAnActiveWindowCancels() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.active = nil
        harness.timer.fire()
        #expect(harness.typed.isEmpty)
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
    }

    @Test func aFilesWindowWithoutWMClassCancels() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(ActiveWindow(id: 20, appIdentifier: nil))
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(harness.coordinator.state == .idle)
        #expect(harness.typed.isEmpty)
    }

    /// The path production takes: change events do not read the window kind (they report every window as normal),
    /// so a dialog reaches settling and only the fresh read before typing rejects it.
    @Test func aDialogReportedAsNormalIsRejectedByTheFreshRead() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(ActiveWindow(id: 25, appIdentifier: "org.gnome.Nautilus"))
        #expect(harness.coordinator.state == .settling(window: 25))
        harness.active = ActiveWindow(id: 25, appIdentifier: "org.gnome.Nautilus", isNormal: false)
        harness.timer.fire()
        #expect(harness.typed.isEmpty)
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(harness.coordinator.state == .idle)
    }

    /// The rule itself: a window known to be a dialog is never a Files window, also on a change event.
    @Test func aNautilusDialogWhileWaitingCancelsAndNothingIsTyped() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(ActiveWindow(id: 25, appIdentifier: "org.gnome.Nautilus", isNormal: false))
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(harness.coordinator.state == .idle)
        #expect(!harness.timer.isWaiting)
        #expect(harness.typed.isEmpty)
    }

    @Test func aFreshWindowThatIsNotNormalCancelsInsteadOfTyping() {
        let harness = Harness()
        harness.requestFiles()
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.active = ActiveWindow(id: Harness.filesID, appIdentifier: "org.gnome.Nautilus", isNormal: false)
        harness.timer.fire()
        #expect(harness.typed.isEmpty)
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(harness.coordinator.state == .idle)
    }

    @Test func aHeldModifierCancelsInsteadOfTyping() {
        let harness = Harness()
        harness.requestFiles()
        harness.active = Harness.files
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.modifiersHeld = true
        harness.timer.fire()
        #expect(harness.typed.isEmpty)
        #expect(harness.hints == [LinuxSearchMenu.releaseModifiersHint])
        #expect(harness.coordinator.state == .idle)
    }

    @Test func withoutAHeldModifierTheTextIsTyped() {
        let harness = Harness()
        harness.requestFiles()
        harness.active = Harness.files
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.modifiersHeld = false
        harness.timer.fire()
        #expect(harness.typed.count == 1)
        #expect(harness.hints.isEmpty)
    }

    @Test func aFailedTypingGivesAHint() {
        let harness = Harness()
        harness.typingSucceeds = false
        harness.requestFiles()
        harness.active = Harness.files
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.timer.fire()
        #expect(harness.typed.count == 1)
        #expect(harness.hints == [LinuxSearchMenu.openFailedHint])
        #expect(harness.logs.last == "search: typing failed")
        #expect(harness.coordinator.state == .idle)
    }

    @Test func aStrokeWhileWaitingOrSettlingCancelsWithAHint() {
        let waiting = Harness()
        waiting.requestFiles()
        waiting.coordinator.strokePressed()
        #expect(waiting.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(waiting.coordinator.state == .idle)

        let settling = Harness()
        settling.requestFiles()
        settling.coordinator.activeWindowChanged(Harness.files)
        settling.coordinator.strokePressed()
        #expect(settling.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(!settling.timer.isWaiting)
    }

    @Test func aStrokeWhileIdleDoesNothing() {
        let harness = Harness()
        harness.coordinator.strokePressed()
        #expect(harness.sent.isEmpty)
    }

    // MARK: Delayed modifier answer

    @Test func aDelayedAnswerTypesOnceItArrives() {
        let harness = Harness()
        harness.settleWithDelayedAnswer()
        #expect(harness.typed.isEmpty)
        harness.answerModifierQueries()
        #expect(harness.typed.count == 1)
        #expect(harness.coordinator.state == .idle)
    }

    @Test func aWindowChangeBeforeTheAnswerTypesNothing() {
        let harness = Harness()
        harness.settleWithDelayedAnswer()
        harness.active = ActiveWindow(id: 40, appIdentifier: "firefox")
        harness.coordinator.activeWindowChanged(ActiveWindow(id: 40, appIdentifier: "firefox"))
        harness.answerModifierQueries()
        #expect(harness.typed.isEmpty)
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
    }

    /// The window can change before the change is reported, so the answer is checked against a fresh read.
    @Test func anUnreportedWindowChangeBeforeTheAnswerTypesNothing() {
        let harness = Harness()
        harness.settleWithDelayedAnswer()
        harness.active = ActiveWindow(id: 40, appIdentifier: "firefox")
        harness.answerModifierQueries()
        #expect(harness.typed.isEmpty)
        #expect(harness.hints == [LinuxSearchMenu.filesNotReadyHint])
        #expect(harness.coordinator.state == .idle)
    }

    @Test func aStrokeBeforeTheAnswerTypesNothing() {
        let harness = Harness()
        harness.settleWithDelayedAnswer()
        harness.coordinator.strokePressed()
        harness.answerModifierQueries()
        #expect(harness.typed.isEmpty)
    }

    @Test func aStopBeforeTheAnswerTypesNothing() {
        let harness = Harness()
        harness.settleWithDelayedAnswer()
        harness.coordinator.stop()
        harness.answerModifierQueries()
        #expect(harness.typed.isEmpty)
    }

    /// An old answer must not type the text of a newer request, even when that one has settled on the same window.
    @Test func anAnswerForAnOlderRequestIsDropped() throws {
        let harness = Harness()
        harness.settleWithDelayedAnswer()
        let oldAnswer = try #require(harness.unansweredQueries.first)
        harness.active = Harness.source
        harness.requestFiles()
        harness.active = Harness.files
        harness.coordinator.activeWindowChanged(Harness.files)
        harness.timer.fire()
        oldAnswer(false)
        #expect(harness.typed.isEmpty)
        #expect(harness.coordinator.state == .settling(window: Harness.filesID))
    }

    // MARK: Privacy

    @Test func neitherLogsNorMessagesContainTheQuery() {
        let secret = "geheim"
        // Every path: success, typing failure, deadline, launch failure, wrong window, untypable layout.
        let scenarios: [(Harness) -> Void] = [
            { harness in
                harness.requestFiles(secret)
                harness.coordinator.activeWindowChanged(Harness.files)
                harness.active = Harness.files
                harness.timer.fire()
            },
            { harness in
                harness.typingSucceeds = false
                harness.requestFiles(secret)
                harness.coordinator.activeWindowChanged(Harness.files)
                harness.active = Harness.files
                harness.timer.fire()
            },
            { harness in
                harness.requestFiles(secret)
                harness.timer.fire()
            },
            { harness in
                harness.requestFiles(secret)
                harness.coordinator.filesLaunchFailed()
            },
            { harness in
                harness.requestFiles(secret)
                harness.coordinator.activeWindowChanged(ActiveWindow(id: 77, appIdentifier: "firefox"))
            },
            { harness in
                harness.coordinator.textLayout = nil
                harness.requestFiles(secret)
            },
            { harness in
                harness.coordinator.requestOpen(.default)
                harness.active = ActiveWindow(id: 5, appIdentifier: "x")
                harness.coordinator.filesRequested(query: secret)
            },
        ]
        for scenario in scenarios {
            let harness = Harness()
            scenario(harness)
            #expect(!harness.logs.contains { $0.contains(secret) })
            for message in harness.sent {
                #expect(!"\(message)".contains(secret), "\(message)")
            }
        }
    }
}
