import ApplicationServices
import GestoCore
import Testing

@MainActor
private final class FakeSelectedText: SelectedTextSource {
    var text: String?
    private(set) var reads = 0

    func selectedText() -> String? {
        reads += 1
        return text
    }
}

@MainActor
private final class RecordingLauncher: SearchLaunching {
    private(set) var launched: [SearchMenuSelection] = []
    private(set) var sources: [AXUIElement?] = []

    func launch(_ selection: SearchMenuSelection, sourceElement: AXUIElement?) {
        launched.append(selection)
        sources.append(sourceElement)
    }

    func cancelPendingTyping() {}
}

/// Everything the controller reports back to the panel.
@MainActor
private final class OpenRecord {
    private(set) var opened: [(content: SearchMenuContent, origin: GesturePoint, gesture: Gesture)] = []
    private(set) var rowCounts: [Int] = []

    func open(_ content: SearchMenuContent, _ origin: GesturePoint, _ gesture: Gesture) {
        opened.append((content, origin, gesture))
    }

    func originFor(_ anchor: GesturePoint, _ rowCount: Int) -> GesturePoint {
        rowCounts.append(rowCount)
        return GesturePoint(x: anchor.x + 4, y: anchor.y + 4, timestamp: anchor.timestamp)
    }
}

/// The controller runs its work in deferred main-actor tasks; yielding a few times lets them finish.
@MainActor
private func settle() async {
    for _ in 0..<5 {
        await Task.yield()
    }
}

@MainActor
@Suite("Search menu controller")
struct SearchMenuControllerTests {
    private let gesture = Gesture(.down, .right)
    private let anchor = GesturePoint(x: 100, y: 100, timestamp: 3)

    private func makeController(
        text: String?,
        entries: [SearchMenuEntry] = SearchMenuEntry.defaults,
        record: OpenRecord,
        launcher: RecordingLauncher
    ) -> (SearchMenuController, FakeSelectedText) {
        let selected = FakeSelectedText()
        selected.text = text
        let controller = SearchMenuController(
            selectedText: selected,
            entries: { entries },
            origin: { record.originFor($0, $1) },
            open: { record.open($0, $1, $2) },
            launcher: launcher
        )
        return (controller, selected)
    }

    @Test func noSelectionOpensNothing() async {
        let record = OpenRecord()
        let (controller, _) = makeController(text: nil, record: record, launcher: RecordingLauncher())
        controller.requestOpen(for: gesture, at: anchor)
        await settle()
        #expect(record.opened.isEmpty)
    }

    @Test func whitespaceOnlySelectionOpensNothing() async {
        let record = OpenRecord()
        let (controller, _) = makeController(text: " \n\t ", record: record, launcher: RecordingLauncher())
        controller.requestOpen(for: gesture, at: anchor)
        await settle()
        #expect(record.opened.isEmpty)
    }

    @Test func noEnabledEntryOpensNothing() async {
        let record = OpenRecord()
        let disabled = SearchMenuEntry.defaults.map { entry -> SearchMenuEntry in
            var copy = entry
            copy.isEnabled = false
            return copy
        }
        let (controller, _) = makeController(text: "hallo", entries: disabled, record: record, launcher: RecordingLauncher())
        controller.requestOpen(for: gesture, at: anchor)
        await settle()
        #expect(record.opened.isEmpty)
    }

    @Test func cancelBeforeTheReadOpensNothing() async {
        let record = OpenRecord()
        let (controller, selected) = makeController(text: "hallo", record: record, launcher: RecordingLauncher())
        controller.requestOpen(for: gesture, at: anchor)
        controller.cancelPendingOpen()
        await settle()
        #expect(record.opened.isEmpty)
        #expect(selected.reads == 0)
    }

    @Test func latestRequestWinsOverAnEarlierOne() async {
        let record = OpenRecord()
        let (controller, selected) = makeController(text: "hallo", record: record, launcher: RecordingLauncher())
        controller.requestOpen(for: gesture, at: anchor)
        controller.requestOpen(for: gesture, at: GesturePoint(x: 300, y: 300, timestamp: 4))
        await settle()
        #expect(record.opened.count == 1)
        #expect(record.opened.first?.origin == GesturePoint(x: 304, y: 304, timestamp: 4))
        #expect(selected.reads == 1)
    }

    @Test func opensWithTheSnapshotAndTheGesture() async {
        let record = OpenRecord()
        let (controller, _) = makeController(text: "  Größe\nfrage ", record: record, launcher: RecordingLauncher())
        controller.requestOpen(for: gesture, at: anchor)
        await settle()
        #expect(record.opened.count == 1)
        #expect(record.opened.first?.content.query.text == "Größe frage")
        #expect(record.opened.first?.content.entries.count == SearchMenuEntry.defaults.count)
        #expect(record.opened.first?.gesture == gesture)
    }

    @Test func originGetsTheRowCount() async {
        let record = OpenRecord()
        let (controller, _) = makeController(text: "hallo", record: record, launcher: RecordingLauncher())
        controller.requestOpen(for: gesture, at: anchor)
        await settle()
        #expect(record.rowCounts == [SearchMenuEntry.defaults.count])
        #expect(record.opened.first?.origin == GesturePoint(x: 104, y: 104, timestamp: 3))
    }

    @Test func selectDefersToTheLauncher() async {
        let launcher = RecordingLauncher()
        let (controller, _) = makeController(text: "x", record: OpenRecord(), launcher: launcher)
        let selection = SearchMenuSelection(
            entry: SearchMenuEntry.defaults[0],
            query: SearchQuery(selection: "x")!
        )
        controller.select(selection)
        #expect(launcher.launched.isEmpty)
        await settle()
        #expect(launcher.launched == [selection])
    }

    @Test func selectionCarriesTheElementFocusedWhenTheMenuOpened() async {
        let launcher = RecordingLauncher()
        let source = AXUIElementCreateApplication(5001)
        let selected = FakeSelectedText()
        selected.text = "hallo"
        let controller = SearchMenuController(
            selectedText: selected,
            entries: { SearchMenuEntry.defaults },
            origin: { anchor, _ in anchor },
            open: { _, _, _ in },
            launcher: launcher,
            sourceElement: { source }
        )
        controller.requestOpen(for: gesture, at: anchor)
        await settle()
        controller.select(SearchMenuSelection(entry: SearchMenuEntry.defaults[0], query: SearchQuery(selection: "hallo")!))
        await settle()
        #expect(launcher.sources.count == 1)
        #expect(launcher.sources.first.map { CFEqual($0, source) } == true)
    }
}
