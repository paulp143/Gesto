import Testing

@MainActor
private final class FakeWindow: SettingsWindowHandle {
    var onClose: (@MainActor () -> Void)?
    private(set) var showCount = 0

    func show() {
        showCount += 1
    }

    /// Mirrors `AppKitSettingsWindow.windowWillClose`: clear first, then call.
    func simulateClose() {
        let callback = onClose
        onClose = nil
        callback?()
    }
}

@MainActor
private final class FakeFactory: SettingsWindowFactory {
    var made: [FakeWindow] = []
    var receivedSelections: [SettingsTabSelection] = []

    func makeWindow(selection: SettingsTabSelection) -> any SettingsWindowHandle {
        receivedSelections.append(selection)
        let window = FakeWindow()
        made.append(window)
        return window
    }
}

@MainActor
@Suite("SettingsWindowController")
struct SettingsWindowControllerTests {
    @Test("creates no window before the first show")
    func startsWithoutWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        #expect(!controller.isWindowOpen)
        #expect(factory.made.isEmpty)
    }

    @Test("first show creates and shows exactly one window")
    func firstShowCreatesAndShowsOneWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        #expect(factory.made.count == 1)
        #expect(factory.made[0].showCount == 1)
        #expect(controller.isWindowOpen)
    }

    @Test("second show reuses the open window")
    func secondShowReusesSameWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        controller.show()
        #expect(factory.made.count == 1)
        #expect(factory.made[0].showCount == 2)
    }

    @Test("close releases the window")
    func closeReleasesWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        weak let weakWindow = factory.made.first
        factory.made[0].simulateClose()
        factory.made.removeAll()
        #expect(!controller.isWindowOpen)
        #expect(weakWindow == nil)
    }

    @Test("show after close creates a new window")
    func showAfterCloseCreatesNewWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        factory.made[0].simulateClose()
        controller.show()
        #expect(factory.made.count == 2)
        #expect(controller.isWindowOpen)
    }

    @Test("a late close of an old window keeps the new one")
    func staleCloseDoesNotDropNewWindow() throws {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        let staleCallback = try #require(factory.made[0].onClose)
        factory.made[0].simulateClose()
        controller.show()
        staleCallback()
        #expect(controller.isWindowOpen)
    }

    @Test("show with a tab selects it and passes the shared selection")
    func showWithTabSelectsTab() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show(tab: .permissions)
        #expect(controller.selection.tab == .permissions)
        #expect(factory.receivedSelections.first === controller.selection)
    }

    @Test("show with a tab on an open window switches the tab and reuses the window")
    func showWithTabOnOpenWindowSwitchesTab() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        controller.show(tab: .permissions)
        #expect(factory.made.count == 1)
        #expect(factory.made[0].showCount == 2)
        #expect(controller.selection.tab == .permissions)
    }

    @Test("show without a tab keeps the last selection across close")
    func showWithoutTabKeepsSelection() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show(tab: .gestures)
        factory.made[0].simulateClose()
        controller.show()
        #expect(controller.selection.tab == .gestures)
    }
}
