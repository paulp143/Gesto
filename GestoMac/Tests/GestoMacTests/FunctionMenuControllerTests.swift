import GestoCore
import Testing

/// The controller runs its work in deferred main-actor tasks; yielding a few times lets them finish.
@MainActor
private func settle() async {
    for _ in 0..<5 {
        await Task.yield()
    }
}

/// Records what the controller opens and what it performs (issue #318).
@MainActor
private final class FunctionMenuRecorder {
    private(set) var opened: [(content: FunctionMenuContent, origin: GesturePoint, gesture: Gesture)] = []
    private(set) var performed: [BoundAction] = []
    private var choosers: [@MainActor (FunctionMenuEntry) -> Void] = []

    func open(
        _ content: FunctionMenuContent,
        _ origin: GesturePoint,
        _ gesture: Gesture,
        _ choose: @escaping @MainActor (FunctionMenuEntry) -> Void
    ) {
        opened.append((content, origin, gesture))
        choosers.append(choose)
    }

    func choose(_ entry: FunctionMenuEntry) {
        choosers.last?(entry)
    }

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

@MainActor
@Suite("Function menu controller")
struct FunctionMenuControllerTests {
    private static let origin = GesturePoint(x: 40, y: 50, timestamp: 0)
    private static let gesture = Gesture(.down, .right, .down)

    private static func entry(_ title: String = "New Message") -> FunctionMenuEntry {
        FunctionMenuEntry(title: title, icon: nil, keys: KeyCombination(key: "n", modifiers: [.command])!)
    }

    private static func profile(menu: [FunctionMenuEntry]?) -> ActionProfile {
        ActionProfile(bundleIdentifier: "com.apple.mail", source: "mail.json", bindings: ActionBindings(), menu: menu)
    }

    @Test func opensWithEntriesOnNextTurn() async {
        let recorder = FunctionMenuRecorder()
        let current = Self.profile(menu: [Self.entry()])
        let controller = FunctionMenuController(
            profile: { current },
            open: recorder.open,
            perform: recorder.perform
        )
        controller.requestOpen(for: Self.gesture, at: Self.origin)
        #expect(recorder.opened.isEmpty)
        await settle()
        #expect(recorder.opened.count == 1)
        #expect(recorder.opened.first?.content.entries == [Self.entry()])
        #expect(recorder.opened.first?.gesture == Self.gesture)
        #expect(recorder.opened.first?.origin == Self.origin)
    }

    @Test func noProfileOpensNothing() async {
        let recorder = FunctionMenuRecorder()
        let controller = FunctionMenuController(profile: { nil }, open: recorder.open, perform: recorder.perform)
        controller.requestOpen(for: Self.gesture, at: Self.origin)
        await settle()
        #expect(recorder.opened.isEmpty)
    }

    @Test func explicitEmptyMenuOpensNothing() async {
        let recorder = FunctionMenuRecorder()
        let controller = FunctionMenuController(
            profile: { Self.profile(menu: []) },
            open: recorder.open,
            perform: recorder.perform
        )
        controller.requestOpen(for: Self.gesture, at: Self.origin)
        await settle()
        #expect(recorder.opened.isEmpty)
    }

    @Test func cancelDropsPendingOpen() async {
        let recorder = FunctionMenuRecorder()
        let controller = FunctionMenuController(
            profile: { Self.profile(menu: [Self.entry()]) },
            open: recorder.open,
            perform: recorder.perform
        )
        controller.requestOpen(for: Self.gesture, at: Self.origin)
        controller.cancelPendingOpen()
        await settle()
        #expect(recorder.opened.isEmpty)
    }

    @Test func choosingPerformsCustomShortcutAfterSettling() async {
        let recorder = FunctionMenuRecorder()
        let controller = FunctionMenuController(
            profile: { Self.profile(menu: [Self.entry()]) },
            open: recorder.open,
            perform: recorder.perform,
            frontmostApp: { "com.apple.mail" }
        )
        controller.requestOpen(for: Self.gesture, at: Self.origin)
        await settle()
        recorder.choose(Self.entry())
        // The keystroke goes out one main-actor turn later, after the menu has closed (decision 9).
        #expect(recorder.performed.isEmpty)
        await settle()
        #expect(recorder.performed == [.custom(Self.entry().action)])
    }

    @Test func choiceDroppedWithoutSourceApp() async {
        // Without a bundle identifier at open nothing can be checked, so nothing is sent (review finding, fail-open).
        let recorder = FunctionMenuRecorder()
        let controller = FunctionMenuController(
            profile: { Self.profile(menu: [Self.entry()]) },
            open: recorder.open,
            perform: recorder.perform,
            frontmostApp: { nil }
        )
        controller.requestOpen(for: Self.gesture, at: Self.origin)
        await settle()
        recorder.choose(Self.entry())
        await settle()
        #expect(recorder.performed.isEmpty)
    }

    @Test func choiceDroppedWhenFrontmostAppChanged() async {
        // The source app must still be in front when the keystroke goes out (security review L2).
        let recorder = FunctionMenuRecorder()
        var front: String? = "com.apple.mail"
        let controller = FunctionMenuController(
            profile: { Self.profile(menu: [Self.entry()]) },
            open: recorder.open,
            perform: recorder.perform,
            frontmostApp: { front }
        )
        controller.requestOpen(for: Self.gesture, at: Self.origin)
        await settle()
        recorder.choose(Self.entry())
        front = "com.apple.finder"
        await settle()
        #expect(recorder.performed.isEmpty)
    }

    @Test func profileIsCapturedAtGestureTime() async {
        let recorder = FunctionMenuRecorder()
        var current = Self.profile(menu: [Self.entry("Old")])
        let controller = FunctionMenuController(
            profile: { current },
            open: recorder.open,
            perform: recorder.perform
        )
        controller.requestOpen(for: Self.gesture, at: Self.origin)
        current = Self.profile(menu: [Self.entry("New")])
        await settle()
        #expect(recorder.opened.first?.content.entries.map(\.title) == ["Old"])
    }
}
