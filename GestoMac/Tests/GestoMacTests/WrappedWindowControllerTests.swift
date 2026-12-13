import GestoCore
import Testing

/// A window that records what it was asked to show and can be closed by the test, like a user would.
@MainActor
private final class FakeWrappedWindow: WrappedWindowHandle {
    var onClose: (@MainActor () -> Void)?
    private(set) var shownModels: [WrappedModel] = []

    func show(model: WrappedModel) {
        shownModels.append(model)
    }

    func close() {
        userClose()
    }

    /// The closing that a user or the window itself causes. The callback stays set, so a second call simulates
    /// a late close report that reaches the controller again.
    func userClose() {
        onClose?()
    }
}

@MainActor
private final class FakeWrappedWindowFactory: WrappedWindowFactory {
    private(set) var made: [FakeWrappedWindow] = []

    func makeWindow() -> any WrappedWindowHandle {
        let window = FakeWrappedWindow()
        made.append(window)
        return window
    }
}

/// The exporter these tests hold; they never call it.
@MainActor
private final class IdleExporter: WrappedExporting {
    func export(_ model: WrappedModel) -> Bool {
        false
    }
}

@Suite("Wrapped window controller (issue #217)")
@MainActor
struct WrappedWindowControllerTests {
    private static func model() -> WrappedModel {
        let report = WrappedReport(
            period: WrappedPeriod(year: 2027)!,
            totalGestures: 10,
            countedDays: 10,
            topGestures: [],
            topApps: [],
            mostActiveDay: nil,
            longestStreak: nil,
            months: [],
            ringLaunches: 0,
            topRingApps: [],
            titleProfile: WrappedTitleProfile(total: 10),
            title: .allRounder,
            tips: []
        )
        return WrappedModel(report: report, appName: { _ in nil }, userShortcutTitles: [:], exporter: IdleExporter())
    }

    @Test("the first show creates one window and reports that it is open")
    func firstShowOpensOneWindow() {
        let factory = FakeWrappedWindowFactory()
        let controller = WrappedWindowController(factory: factory)
        var presence: [Bool] = []
        controller.onWindowPresenceChange = { presence.append($0) }

        controller.show(model: Self.model())

        #expect(factory.made.count == 1)
        #expect(factory.made[0].shownModels.count == 1)
        #expect(controller.isWindowOpen)
        #expect(presence == [true])
    }

    @Test("a second show replaces the content of the open window and creates no new one")
    func secondShowReplacesContent() {
        let factory = FakeWrappedWindowFactory()
        let controller = WrappedWindowController(factory: factory)

        controller.show(model: Self.model())
        controller.show(model: Self.model())

        #expect(factory.made.count == 1)
        #expect(factory.made[0].shownModels.count == 2)
    }

    @Test("closing the window drops it and reports that it is closed; the next show creates a new one")
    func closeDropsWindow() {
        let factory = FakeWrappedWindowFactory()
        let controller = WrappedWindowController(factory: factory)
        var presence: [Bool] = []
        controller.onWindowPresenceChange = { presence.append($0) }

        controller.show(model: Self.model())
        factory.made[0].userClose()
        #expect(!controller.isWindowOpen)
        #expect(presence == [true, false])

        controller.show(model: Self.model())
        #expect(factory.made.count == 2)
        #expect(presence == [true, false, true])
    }

    @Test("a late close of an older window does not drop the newer one")
    func lateCloseIsIgnored() {
        let factory = FakeWrappedWindowFactory()
        let controller = WrappedWindowController(factory: factory)

        controller.show(model: Self.model())
        let older = factory.made[0]
        older.userClose()
        controller.show(model: Self.model())
        // The old window reports its close a second time, as a late callback could.
        older.userClose()

        #expect(controller.isWindowOpen)
        #expect(factory.made[1].shownModels.count == 1)
    }
}
