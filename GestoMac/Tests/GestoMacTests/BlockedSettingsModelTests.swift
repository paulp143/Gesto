import GestoCore
import Testing

@MainActor
@Suite("Blocked settings model")
struct BlockedSettingsModelTests {
    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private func makeModel(
        settings: SettingsModel,
        picker: FakeApplicationPicker = FakeApplicationPicker(),
        host: String? = nil,
        ownBundleIdentifier: String? = "com.gesto.app"
    ) -> BlockedSettingsModel {
        BlockedSettingsModel(
            settings: settings,
            picker: picker,
            currentHost: { host },
            ownBundleIdentifier: ownBundleIdentifier
        )
    }

    private let finder = LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!
    private let photoshop = LauncherApp(bundleIdentifier: "com.adobe.Photoshop", name: "Photoshop")!

    @Test("Apps keep their insertion order, sites are sorted")
    func appsKeepOrderSitesSorted() {
        let settings = makeSettings()
        settings.disableApp(photoshop, reservedBundleIdentifiers: [])
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        settings.disableSite("zeta.example")
        settings.disableSite("alpha.example")
        let model = makeModel(settings: settings)

        #expect(model.apps.map(\.bundleIdentifier) == ["com.adobe.Photoshop", "com.apple.finder"])
        #expect(model.sites == ["alpha.example", "zeta.example"])
    }

    @Test("Cancelling the app picker changes nothing and shows no message")
    func addAppCancelledChangesNothing() {
        let settings = makeSettings()
        let model = makeModel(settings: settings, picker: FakeApplicationPicker(result: .cancelled))

        model.addApp()

        #expect(model.apps.isEmpty)
        #expect(model.appMessage == nil)
    }

    @Test("An item without bundle identifier shows an error")
    func addAppInvalidShowsError() {
        let settings = makeSettings()
        let model = makeModel(settings: settings, picker: FakeApplicationPicker(result: .invalid))

        model.addApp()

        #expect(model.apps.isEmpty)
        #expect(model.appMessage == BlockedSettingsModel.Message(
            text: AppMenuSettingsModel.invalidAppMessage,
            isError: true
        ))
    }

    @Test("Gesto itself cannot be blocked: error, nothing stored")
    func addAppOwnAppShowsErrorAndStoresNothing() {
        let settings = makeSettings()
        let ownApp = LauncherApp(bundleIdentifier: "COM.GESTO.APP", name: "Gesto")!
        let model = makeModel(
            settings: settings,
            picker: FakeApplicationPicker(result: .picked(ownApp)),
            ownBundleIdentifier: "com.gesto.app"
        )

        model.addApp()

        #expect(model.apps.isEmpty)
        #expect(model.appMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.ownAppMessage,
            isError: true
        ))
    }

    @Test("A duplicate app shows an info message, not an error")
    func addAppDuplicateShowsInfo() {
        let settings = makeSettings()
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        let model = makeModel(settings: settings, picker: FakeApplicationPicker(result: .picked(finder)))

        model.addApp()

        #expect(model.apps.count == 1)
        #expect(model.appMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.alreadyBlockedMessage(name: "Finder"),
            isError: false
        ))
    }

    @Test("Adding an app stores it and clears an earlier message")
    func addAppAddedClearsMessage() {
        let settings = makeSettings()
        let picker = FakeApplicationPicker(result: .invalid)
        let model = makeModel(settings: settings, picker: picker)
        model.addApp()
        #expect(model.appMessage != nil)

        picker.result = .picked(finder)
        model.addApp()

        #expect(model.apps.map(\.bundleIdentifier) == ["com.apple.finder"])
        #expect(model.appMessage == nil)
    }

    @Test("Removing an app clears its message and its entry")
    func removeAppClearsMessageAndEntry() {
        let settings = makeSettings()
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        let model = makeModel(settings: settings, picker: FakeApplicationPicker(result: .picked(finder)))
        model.addApp()
        #expect(model.appMessage != nil)

        model.removeApp(bundleIdentifier: "com.apple.finder")

        #expect(model.apps.isEmpty)
        #expect(model.appMessage == nil)
    }

    @Test("Removing a site clears its message and its entry")
    func removeSiteClearsMessageAndEntry() {
        let settings = makeSettings()
        settings.disableSite("example.com")
        let model = makeModel(settings: settings)
        model.disableCurrentSite()
        #expect(model.siteMessage != nil)

        model.removeSite("example.com")

        #expect(model.sites.isEmpty)
        #expect(model.siteMessage == nil)
    }

    @Test("No readable page shows an error and changes nothing")
    func disableCurrentSiteNilShowsError() {
        let settings = makeSettings()
        let model = makeModel(settings: settings, host: nil)

        model.disableCurrentSite()

        #expect(settings.disabledSites.isEmpty)
        #expect(model.siteMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.noSiteMessage,
            isError: true
        ))
    }

    @Test("The host is stored normalized and the message names it")
    func disableCurrentSiteStoresNormalized() {
        let settings = makeSettings()
        let model = makeModel(settings: settings, host: "www.Example.com")

        model.disableCurrentSite()

        #expect(model.sites == ["example.com"])
        #expect(model.siteMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.siteAddedMessage("example.com"),
            isError: false
        ))
    }

    @Test("A subdomain of a blocked site is reported as already covered")
    func disableCurrentSiteSubdomainAlreadyCovered() {
        let settings = makeSettings()
        settings.disableSite("example.com")
        let model = makeModel(settings: settings, host: "shop.example.com")

        model.disableCurrentSite()

        #expect(model.sites == ["example.com"])
        #expect(model.siteMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.siteAlreadyMessage("shop.example.com"),
            isError: false
        ))
    }

    @Test("Disabling the current site reads the page exactly once")
    func disableCurrentSiteReadsOnce() {
        let settings = makeSettings()
        var reads = 0
        let model = BlockedSettingsModel(
            settings: settings,
            picker: FakeApplicationPicker(),
            currentHost: {
                reads += 1
                return "example.com"
            },
            ownBundleIdentifier: nil
        )

        model.disableCurrentSite()

        #expect(reads == 1)
    }

    @Test("HUD text covers all site outcomes")
    func hudTextForAllOutcomes() {
        #expect(BlockedSettingsModel.hudText(for: .added(host: "example.com")) == "Gesten auf example.com deaktiviert")
        #expect(BlockedSettingsModel.hudText(for: .alreadyCovered(host: "example.com")) == "Gesten auf example.com bereits deaktiviert")
        #expect(BlockedSettingsModel.hudText(for: .unreadable) == "Keine Website erkannt")
    }

    @Test("A paused domain that is blocked again gets its own hint and HUD text")
    func resumedSiteTexts() {
        #expect(BlockedSettingsModel.hudText(for: .resumed(host: "example.com")) == "Gesten auf example.com wieder deaktiviert")
        #expect(BlockedSettingsModel.siteMessage(for: .resumed(host: "example.com")) == BlockedSettingsModel.Message(
            text: "Gesten auf example.com wieder deaktiviert.",
            isError: false
        ))
        #expect(BlockedSettingsModel.appResumedMessage(name: "Finder") == "Finder ist wieder gesperrt.")
    }

    @Test("Without an own bundle identifier any app can be blocked")
    func nilOwnIdentifierAcceptsAnyApp() {
        let settings = makeSettings()
        let ownApp = LauncherApp(bundleIdentifier: "com.gesto.app", name: "Gesto")!
        let model = makeModel(
            settings: settings,
            picker: FakeApplicationPicker(result: .picked(ownApp)),
            ownBundleIdentifier: nil
        )

        model.addApp()

        #expect(model.apps.map(\.bundleIdentifier) == ["com.gesto.app"])
        #expect(model.appMessage == nil)
    }
}
