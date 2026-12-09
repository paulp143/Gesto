import AppKit
import ApplicationServices
import GestoCore
import Testing

/// Runs the scheduled action only when the test fires it, and records every schedule and cancel.
@MainActor
private final class ManualTimer: OneShotTimer {
    private(set) var scheduled: [Duration] = []
    private(set) var cancels = 0
    private var pending: (@MainActor () -> Void)?

    var hasPending: Bool { pending != nil }

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) {
        scheduled.append(delay)
        pending = action
    }

    func cancel() {
        cancels += 1
        pending = nil
    }

    func fire() {
        let action = pending
        pending = nil
        action?()
    }
}

@MainActor
private final class RecordingTyper: TextTyper {
    private(set) var typed: [String] = []

    func type(_ text: String) {
        typed.append(text)
    }
}

@MainActor
private final class FixedFocus: FocusedFieldInspecting {
    var field: FocusedField?
    var element: AXUIElement?

    func focusedField() -> FocusedField? {
        field
    }

    func focusedElement() -> AXUIElement? {
        element
    }
}

@MainActor
private final class Harness {
    let timer = ManualTimer()
    let typer = RecordingTyper()
    let focus = FixedFocus()
    private(set) var opened: [URL] = []
    private(set) var posted: [CGEventFlags] = []
    private(set) var beeps = 0
    var browserAccepts = true

    lazy var launcher = MacSearchLauncher(
        openURL: { [unowned self] url in
            self.opened.append(url)
            return self.browserAccepts
        },
        postShortcut: { [unowned self] shortcut in self.posted.append(shortcut.modifiers) },
        typer: typer,
        focusedField: focus,
        timer: timer,
        onFailure: { [unowned self] in self.beeps += 1 }
    )
}

private let spotlightSelection = SearchMenuSelection(
    entry: SearchMenuEntry(id: "spotlight", target: .spotlight)!,
    query: SearchQuery(selection: "hallo")!
)

private let finderSelection = SearchMenuSelection(
    entry: SearchMenuEntry(id: "finder", target: .finder)!,
    query: SearchQuery(selection: "hallo")!
)

private func webSelection(query: String) -> SearchMenuSelection {
    let engine = SearchWebEngine(name: "Google", urlTemplate: "https://www.google.com/search?q=%s")!
    return SearchMenuSelection(
        entry: SearchMenuEntry(id: "google", target: .web(engine))!,
        query: SearchQuery(selection: query)!
    )
}

@MainActor
@Suite("Search launcher")
struct MacSearchLauncherTests {
    private let campoSearch = FocusedField(bundleIdentifier: "com.apple.campo", role: "AXTextField", subrole: "AXSearchField")
    private let finderSearch = FocusedField(bundleIdentifier: "com.apple.finder", role: "AXTextField", subrole: "AXSearchField")
    private let sourceText = FocusedField(bundleIdentifier: "com.apple.TextEdit", role: "AXTextArea", subrole: nil)

    @Test func webSelectionOpensTheEncodedURL() {
        let harness = Harness()
        harness.launcher.launch(webSelection(query: "a b"), sourceElement: nil)
        #expect(harness.opened.map(\.absoluteString) == ["https://www.google.com/search?q=a%20b"])
        #expect(harness.beeps == 0)
        #expect(harness.timer.scheduled.isEmpty)
    }

    @Test func webFailureBeeps() {
        let harness = Harness()
        harness.browserAccepts = false
        harness.launcher.launch(webSelection(query: "x"), sourceElement: nil)
        #expect(harness.beeps == 1)
    }

    @Test func spotlightPostsCommandSpaceAndSchedulesTheDelay() {
        let harness = Harness()
        harness.launcher.launch(spotlightSelection, sourceElement: nil)
        #expect(harness.posted == [.maskCommand])
        #expect(harness.timer.scheduled == [MacSearchLauncher.spotlightTypingDelay])
        #expect(harness.typer.typed.isEmpty)
    }

    @Test func spotlightTypesWhenItsSearchFieldHasFocus() {
        let harness = Harness()
        harness.focus.field = campoSearch
        harness.focus.element = AXUIElementCreateApplication(4002)
        harness.launcher.launch(spotlightSelection, sourceElement: AXUIElementCreateApplication(4001))
        harness.timer.fire()
        #expect(harness.typer.typed == ["hallo"])
        #expect(harness.beeps == 0)
    }

    @Test func spotlightDoesNotTypeIntoTheSourceApp() {
        let harness = Harness()
        harness.focus.field = sourceText
        harness.launcher.launch(spotlightSelection, sourceElement: nil)
        harness.timer.fire()
        #expect(harness.typer.typed.isEmpty)
        #expect(harness.beeps == 1)
    }

    @Test func spotlightDoesNotTypeWithoutAFocusedField() {
        let harness = Harness()
        harness.focus.field = nil
        harness.launcher.launch(spotlightSelection, sourceElement: nil)
        harness.timer.fire()
        #expect(harness.typer.typed.isEmpty)
        #expect(harness.beeps == 1)
    }

    @Test func finderPostsOptionCommandSpaceAndSchedulesItsDelay() {
        let harness = Harness()
        harness.launcher.launch(finderSelection, sourceElement: nil)
        #expect(harness.posted == [[.maskCommand, .maskAlternate]])
        #expect(harness.timer.scheduled == [MacSearchLauncher.finderTypingDelay])
    }

    @Test func finderTypesOnlyIntoItsSearchField() {
        let harness = Harness()
        harness.focus.field = finderSearch
        harness.focus.element = AXUIElementCreateApplication(4002)
        harness.launcher.launch(finderSelection, sourceElement: AXUIElementCreateApplication(4001))
        harness.timer.fire()
        #expect(harness.typer.typed == ["hallo"])
    }

    @Test func finderDoesNotTypeIntoTheRenameField() {
        let harness = Harness()
        harness.focus.field = FocusedField(bundleIdentifier: "com.apple.finder", role: "AXTextField", subrole: nil)
        harness.launcher.launch(finderSelection, sourceElement: nil)
        harness.timer.fire()
        #expect(harness.typer.typed.isEmpty)
        #expect(harness.beeps == 1)
    }

    @Test func cancelDropsPendingTyping() {
        let harness = Harness()
        harness.focus.field = campoSearch
        harness.launcher.launch(spotlightSelection, sourceElement: nil)
        harness.launcher.cancelPendingTyping()
        #expect(!harness.timer.hasPending)
        harness.timer.fire()
        #expect(harness.typer.typed.isEmpty)
    }

    @Test func newLaunchReplacesPendingTyping() {
        let harness = Harness()
        harness.focus.field = campoSearch
        harness.launcher.launch(spotlightSelection, sourceElement: nil)
        harness.launcher.launch(webSelection(query: "y"), sourceElement: nil)
        #expect(harness.timer.cancels >= 1)
        harness.timer.fire()
        #expect(harness.typer.typed.isEmpty)
    }

    @Test func doesNotTypeIntoTheElementTheSelectionCameFrom() {
        let harness = Harness()
        let source = AXUIElementCreateApplication(4001)
        harness.focus.field = campoSearch
        harness.focus.element = source
        harness.launcher.launch(spotlightSelection, sourceElement: source)
        harness.timer.fire()
        #expect(harness.typer.typed.isEmpty)
        #expect(harness.beeps == 1)
    }

    @Test func typesIntoAnotherFocusedElementThanTheSource() {
        let harness = Harness()
        harness.focus.field = campoSearch
        harness.focus.element = AXUIElementCreateApplication(4002)
        harness.launcher.launch(spotlightSelection, sourceElement: AXUIElementCreateApplication(4001))
        harness.timer.fire()
        #expect(harness.typer.typed == ["hallo"])
    }

    @Test func failsClosedWithoutAKnownSourceElement() {
        let harness = Harness()
        harness.focus.field = campoSearch
        harness.focus.element = AXUIElementCreateApplication(4002)
        harness.launcher.launch(spotlightSelection, sourceElement: nil)
        harness.timer.fire()
        #expect(harness.typer.typed.isEmpty)
        #expect(harness.beeps == 1)
    }

    @Test func failsClosedWithoutAReadableFocusedElement() {
        let harness = Harness()
        harness.focus.field = campoSearch
        harness.focus.element = nil
        harness.launcher.launch(spotlightSelection, sourceElement: AXUIElementCreateApplication(4001))
        harness.timer.fire()
        #expect(harness.typer.typed.isEmpty)
        #expect(harness.beeps == 1)
    }
}
