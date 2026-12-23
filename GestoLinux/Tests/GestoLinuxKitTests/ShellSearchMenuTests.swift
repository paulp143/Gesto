import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

@MainActor
private final class Recorder {
    var sent: [DaemonToShell] = []
    var replies: [AgentToDaemon] = []
    var hints: [String] = []
}

@MainActor
@Suite("Shell search menu")
struct ShellSearchMenuTests {
    private static let template = "https://example.org/search?q=%s"
    private static let items = [
        SearchMenuItem(title: "Example", kind: .web(urlTemplate: template)),
        SearchMenuItem(title: "Files", kind: .files),
    ]

    private let recorder = Recorder()

    private func menu() -> ShellSearchMenu {
        let recorder = recorder
        return ShellSearchMenu(
            send: { recorder.sent.append($0) },
            reply: { recorder.replies.append($0) },
            hint: { recorder.hints.append($0) }
        )
    }

    /// Opens the menu, lets the shell read `text` and forgets what was sent so far; returns the request number.
    private func shown(_ menu: ShellSearchMenu, _ text: String) throws -> Int {
        let id = try opened(menu)
        menu.handle(.selection(id: id, text: PrivateText(text)))
        #expect(recorder.sent.last == .searchMenuShow(id: id, titles: ["Example", "Files"]))
        recorder.sent = []
        return id
    }

    private func opened(_ menu: ShellSearchMenu) throws -> Int {
        menu.open(Self.items)
        let id = try #require(recorder.sent.last.flatMap { message -> Int? in
            if case .selectionRead(let id) = message { return id }
            return nil
        })
        recorder.sent = []
        return id
    }

    private var nothingHappened: Bool {
        recorder.sent.isEmpty && recorder.replies.isEmpty && recorder.hints.isEmpty
    }

    @Test func openingAsksForTheSelectionAndShowsTheTitlesForIt() throws {
        let menu = menu()
        menu.open(Self.items)
        guard case .selectionRead(let id) = recorder.sent.first else {
            Issue.record("no selection request")
            return
        }
        menu.handle(.selection(id: id, text: PrivateText("gesture")))
        #expect(recorder.sent.last == .searchMenuShow(id: id, titles: ["Example", "Files"]))
    }

    @Test func aSecondOpeningUsesANewNumberAndTheOldAnswerCountsNoMore() throws {
        let menu = menu()
        let first = try opened(menu)
        let second = try opened(menu)
        #expect(first != second)
        menu.handle(.selection(id: first, text: PrivateText("old")))
        #expect(nothingHappened)
        menu.handle(.selection(id: second, text: PrivateText("new")))
        #expect(recorder.sent == [.searchMenuShow(id: second, titles: ["Example", "Files"])])
    }

    @Test func nothingSelectedOrOnlyBlanksShowsNoMenu() throws {
        let menu = menu()
        var id = try opened(menu)
        menu.handle(.selectionNone(id: id))
        menu.handle(.selection(id: id, text: PrivateText("late")))
        #expect(nothingHappened)
        id = try opened(menu)
        menu.handle(.selection(id: id, text: PrivateText(" \n\t ")))
        menu.handle(.searchMenuChoose(id: id, row: 0))
        #expect(nothingHappened)
    }

    @Test func aWebRowOpensTheCheckedAddressWithSpecialCharactersEncoded() throws {
        let menu = menu()
        let id = try shown(menu, "Grüße & mehr?")
        menu.handle(.searchMenuChoose(id: id, row: 0))
        #expect(recorder.sent == [.openURI(PrivateText(
            "https://example.org/search?q=Gr%C3%BC%C3%9Fe%20%26%20mehr%3F"
        ))])
        #expect(recorder.replies.isEmpty)
        #expect(recorder.hints.isEmpty)
    }

    @Test func theFilesRowAsksTheDaemonToSearch() throws {
        let menu = menu()
        let id = try shown(menu, "gesture")
        menu.handle(.searchMenuChoose(id: id, row: 1))
        #expect(recorder.replies == [.searchFiles(query: "gesture")])
        #expect(recorder.sent.isEmpty)
    }

    /// 200 characters with combining marks are more bytes than the wire format of the daemon takes.
    @Test func textThatCannotBeTypedGivesTheHint() throws {
        let menu = menu()
        let id = try shown(menu, String(repeating: "e\u{301}\u{302}\u{303}", count: 200))
        menu.handle(.searchMenuChoose(id: id, row: 1))
        #expect(recorder.hints == [LinuxSearchMenu.notTypableHint])
        #expect(recorder.replies.isEmpty)
    }

    @Test func aRowIsChosenOnceAndAnUnknownRowDoesNothing() throws {
        let menu = menu()
        var id = try shown(menu, "gesture")
        menu.handle(.searchMenuChoose(id: id, row: 1))
        menu.handle(.searchMenuChoose(id: id, row: 1))
        #expect(recorder.replies.count == 1)
        id = try shown(menu, "gesture")
        menu.handle(.searchMenuChoose(id: id, row: 9))
        #expect(recorder.sent.isEmpty)
        #expect(recorder.replies.count == 1)
    }

    @Test func closingDiscardsTheTextAndHidesTheMenu() throws {
        let menu = menu()
        let id = try shown(menu, "gesture")
        menu.close()
        #expect(recorder.sent == [.searchMenuHide])
        menu.close()
        #expect(recorder.sent == [.searchMenuHide])
        menu.handle(.searchMenuChoose(id: id, row: 0))
        #expect(recorder.sent == [.searchMenuHide])
        #expect(recorder.replies.isEmpty)
    }

    @Test func aLateSelectionAfterClosingOpensNothing() throws {
        let menu = menu()
        let id = try opened(menu)
        menu.close()
        recorder.sent = []
        menu.handle(.selection(id: id, text: PrivateText("late")))
        #expect(nothingHappened)
    }

    @Test func aDismissedMenuForgetsTheText() throws {
        let menu = menu()
        let id = try shown(menu, "gesture")
        menu.handle(.searchMenuClosed(id: id))
        menu.handle(.searchMenuChoose(id: id, row: 0))
        menu.close()
        #expect(nothingHappened)
    }

    @Test func failuresOfTheShellGiveTheHintOrReachTheDaemon() {
        let menu = menu()
        menu.handle(.uriLaunchFailed)
        #expect(recorder.hints == [LinuxSearchMenu.openFailedHint])
        menu.handle(.filesLaunchFailed)
        #expect(recorder.replies == [.filesLaunchFailed])
    }
}
