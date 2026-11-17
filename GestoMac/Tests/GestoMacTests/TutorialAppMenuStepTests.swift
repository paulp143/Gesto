import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("Tutorial app menu grid")
struct TutorialAppMenuStepTests {
    /// Sign of an offset with a dead zone, so rounding noise of the trigonometry is ignored.
    private func sign(_ value: Double) -> Int {
        value > 0.5 ? 1 : (value < -0.5 ? -1 : 0)
    }

    @Test("every direction appears exactly once")
    func everyDirectionAppearsOnce() {
        let cells = TutorialAppMenuGridLayout.rows.flatMap { $0 }.compactMap { $0 }
        #expect(cells.count == 8)
        for direction in MenuDirection.allCases {
            #expect(cells.filter { $0 == direction }.count == 1)
        }
    }

    @Test("the centre is empty")
    func centreIsEmpty() {
        #expect(TutorialAppMenuGridLayout.direction(row: 1, column: 1) == nil)
    }

    @Test("cells outside the grid are nil", arguments: [(-1, 0), (0, -1), (3, 0), (0, 3)])
    func outOfRangeCellsAreNil(row: Int, column: Int) {
        #expect(TutorialAppMenuGridLayout.direction(row: row, column: column) == nil)
    }

    @Test("cells match the real ring geometry")
    func cellsMatchTheRealRingGeometry() {
        for (row, cells) in TutorialAppMenuGridLayout.rows.enumerated() {
            for (column, cell) in cells.enumerated() {
                guard let direction = cell else { continue }
                let offset = AppMenuRing.standard.iconCenterOffset(for: direction)
                #expect(column - 1 == sign(offset.dx))
                #expect(row - 1 == sign(offset.dy))
            }
        }
    }

    @Test("the grid fits the practice area")
    func gridFitsThePracticeArea() {
        #expect(TutorialAppMenuGridLayout.gridSide <= 250)
    }
}

@MainActor
@Suite("Tutorial app menu step view", .serialized)
struct TutorialAppMenuStepViewTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private func makeSettings() -> (SettingsModel, InMemorySettingsStorage) {
        let storage = InMemorySettingsStorage()
        return (SettingsModel(store: SettingsStore(storage: storage)), storage)
    }

    private func makeHost(
        settings: SettingsModel,
        picker: any ApplicationPicker
    ) -> (NSHostingController<TutorialAppMenuStepView>, AppMenuSettingsModel) {
        let appMenu = AppMenuSettingsModel(settings: settings, picker: picker)
        let view = TutorialAppMenuStepView(
            settings: settings,
            icons: LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() }),
            model: appMenu
        )
        return (NSHostingController(rootView: view), appMenu)
    }

    @Test("lays out within the practice area when empty")
    func laysOutWhenEmpty() {
        let (settings, _) = makeSettings()
        let (host, _) = makeHost(settings: settings, picker: FakeApplicationPicker())
        #expect(host.view.fittingSize.height <= 329)
    }

    @Test("lays out within the practice area with eight apps and an error")
    func laysOutWithEightAppsAndError() throws {
        let (settings, _) = makeSettings()
        for (index, direction) in MenuDirection.allCases.enumerated() {
            let app = try #require(LauncherApp(bundleIdentifier: "com.example.app\(index)", name: "Very Long Application Name \(index)"))
            settings.setLauncherApp(app, for: direction)
        }
        let (host, appMenu) = makeHost(settings: settings, picker: FakeApplicationPicker(result: .invalid))
        appMenu.chooseApp(for: .up)
        #expect(appMenu.errorMessage == AppMenuSettingsModel.invalidAppMessage)
        #expect(host.view.fittingSize.height <= 329)
    }

    @Test("a picked app is stored like in the settings tab")
    func pickedAppIsStored() throws {
        let storage = InMemorySettingsStorage()
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        let mail = try #require(LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail"))
        let (_, appMenu) = makeHost(settings: settings, picker: FakeApplicationPicker(result: .picked(mail)))
        appMenu.chooseApp(for: .upLeft)
        #expect(settings.launcherApps[.upLeft] == mail)
        let reloaded = SettingsModel(store: SettingsStore(storage: storage))
        #expect(reloaded.launcherApps[.upLeft] == mail)
    }

    @Test("clearing empties the slot")
    func clearingEmptiesSlot() throws {
        let (settings, _) = makeSettings()
        let mail = try #require(LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail"))
        settings.setLauncherApp(mail, for: .upLeft)
        let (_, appMenu) = makeHost(settings: settings, picker: FakeApplicationPicker())
        appMenu.clearApp(for: .upLeft)
        #expect(settings.launcherApps[.upLeft] == nil)
    }

    @Test("laying out changes no settings")
    func layingOutChangesNoSettings() {
        let (settings, storage) = makeSettings()
        let before = storage.data
        let (host, _) = makeHost(settings: settings, picker: FakeApplicationPicker())
        _ = host.view.fittingSize
        #expect(storage.data == before)
    }

    @Test("the app-menu explanation mentions the grid")
    func explanationMentionsGrid() {
        let text = TutorialPresentation.explanation(for: .appMenu)
        #expect(text.contains("Feld"))
        #expect(text.contains("×"))
    }

    @Test("the app-menu note names the tab")
    func noteNamesTheTab() {
        #expect(TutorialPresentation.appMenuLaterNote.contains("„App-Menü“"))
    }
}

@MainActor
@Suite("Tutorial settings step", .serialized)
struct TutorialSettingsStepTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    @Test("lays out within the practice area")
    func laysOut() {
        let host = NSHostingController(rootView: TutorialSettingsStepView(openSettings: {}))
        #expect(host.view.fittingSize.height <= 329)
    }

    @Test("laying out does not open the settings")
    func layingOutOpensNothing() {
        var opened = 0
        let host = NSHostingController(rootView: TutorialSettingsStepView(openSettings: { opened += 1 }))
        _ = host.view.fittingSize
        #expect(opened == 0)
    }

    @Test("the settings tour covers three tabs in order")
    func tourCoversThreeTabs() {
        #expect(TutorialPresentation.settingsTour.map(\.tab) == [.gestures, .appMenu, .general])
        #expect(TutorialPresentation.settingsTour.allSatisfy { !$0.text.isEmpty })
    }

    @Test("the open button opens the gestures tab")
    func openButtonOpensGesturesTab() {
        #expect(TutorialPresentation.settingsTourTab == .gestures)
    }

    @Test("the open button title is German")
    func openButtonTitle() {
        #expect(TutorialPresentation.openSettingsTitle == "Einstellungen öffnen")
    }
}
