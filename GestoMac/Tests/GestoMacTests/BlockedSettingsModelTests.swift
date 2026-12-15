import AppKit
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

        #expect(model.appRows.map(\.app.bundleIdentifier) == ["com.adobe.Photoshop", "com.apple.finder"])
        #expect(model.siteRows.map(\.title) == ["alpha.example", "zeta.example"])
    }

    @Test("Cancelling the app picker changes nothing and shows no message")
    func addAppCancelledChangesNothing() {
        let settings = makeSettings()
        let model = makeModel(settings: settings, picker: FakeApplicationPicker(result: .cancelled))

        model.addApp()

        #expect(model.appRows.isEmpty)
        #expect(model.appMessage == nil)
    }

    @Test("An item without bundle identifier shows an error")
    func addAppInvalidShowsError() {
        let settings = makeSettings()
        let model = makeModel(settings: settings, picker: FakeApplicationPicker(result: .invalid))

        model.addApp()

        #expect(model.appRows.isEmpty)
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

        #expect(model.appRows.isEmpty)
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

        #expect(model.appRows.count == 1)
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

        #expect(model.appRows.map(\.app.bundleIdentifier) == ["com.apple.finder"])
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

        #expect(model.appRows.isEmpty)
        #expect(model.appMessage == nil)
    }

    @Test("Removing a site clears its message and its entry")
    func removeSiteClearsMessageAndEntry() {
        let settings = makeSettings()
        settings.disableSite("example.com")
        let model = makeModel(settings: settings)
        model.disableCurrentSite()
        #expect(model.siteMessage != nil)

        model.removeSite(BlockedSite(host: "example.com")!)

        #expect(model.siteRows.isEmpty)
        #expect(model.siteMessage == nil)
    }

    @Test("No readable page shows an error and changes nothing")
    func disableCurrentSiteNilShowsError() {
        let settings = makeSettings()
        let model = makeModel(settings: settings, host: nil)

        model.disableCurrentSite()

        #expect(settings.settings.disabledSites.isEmpty)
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

        #expect(model.siteRows.map(\.title) == ["example.com"])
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

        #expect(model.siteRows.map(\.title) == ["example.com"])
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

        #expect(model.appRows.map(\.app.bundleIdentifier) == ["com.gesto.app"])
        #expect(model.appMessage == nil)
    }
}

@MainActor
@Suite("Blocked settings model entries")
struct BlockedSettingsModelEntriesTests {
    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private func makeModel(
        settings: SettingsModel,
        picker: FakeApplicationPicker = FakeApplicationPicker(),
        icons: LauncherIconCache = LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() })
    ) -> BlockedSettingsModel {
        BlockedSettingsModel(
            settings: settings,
            picker: picker,
            currentHost: { nil },
            ownBundleIdentifier: "com.gesto.app",
            icons: icons
        )
    }

    private let finder = LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!
    private let photoshop = LauncherApp(bundleIdentifier: "com.adobe.Photoshop", name: "Photoshop")!
    private let example = BlockedSite(host: "example.com")!
    private let watch = BlockedSite(host: "youtube.com", path: "/watch")!

    // MARK: Rows

    @Test("App rows keep the insertion order and show paused apps as not blocked")
    func appRowsIncludePaused() {
        let settings = makeSettings()
        settings.disableApp(photoshop, reservedBundleIdentifiers: [])
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        settings.setAppPaused(bundleIdentifier: "com.adobe.Photoshop", paused: true)
        let model = makeModel(settings: settings)

        #expect(model.appRows == [
            BlockedSettingsModel.AppRow(id: "com.adobe.Photoshop", app: photoshop, isBlocked: false),
            BlockedSettingsModel.AppRow(id: "com.apple.finder", app: finder, isBlocked: true),
        ])
    }

    @Test("Site rows are sorted, name the entry and use a globe for domains and a link symbol for links")
    func siteRowsSortedWithSymbols() {
        let settings = makeSettings()
        settings.addSite(BlockedSite(host: "zeta.example")!)
        settings.addSite(watch)
        settings.addSite(example)
        settings.setSitePaused(example, paused: true)
        let model = makeModel(settings: settings)

        #expect(model.siteRows == [
            BlockedSettingsModel.SiteRow(id: example, title: "example.com", symbolName: "globe", isBlocked: false),
            BlockedSettingsModel.SiteRow(id: watch, title: "youtube.com/watch", symbolName: "link", isBlocked: true),
            BlockedSettingsModel.SiteRow(id: BlockedSite(host: "zeta.example")!, title: "zeta.example", symbolName: "globe", isBlocked: true),
        ])
    }

    // MARK: Toggles and removal

    @Test("Switching an app off and on pauses and resumes it and clears its message")
    func setAppToggles() {
        let settings = makeSettings()
        let picker = FakeApplicationPicker(result: .invalid)
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        let model = makeModel(settings: settings, picker: picker)
        model.addApp()
        #expect(model.appMessage != nil)

        model.setApp(bundleIdentifier: "com.apple.finder", blocked: false)
        #expect(model.appRows.map(\.isBlocked) == [false])
        #expect(settings.settings.disabledApps.isEmpty)
        #expect(model.appMessage == nil)

        model.setApp(bundleIdentifier: "com.apple.finder", blocked: true)
        #expect(model.appRows.map(\.isBlocked) == [true])
    }

    @Test("Switching a site off and on pauses and resumes it and clears its message")
    func setSiteToggles() {
        let settings = makeSettings()
        settings.addSite(watch)
        let model = makeModel(settings: settings)
        model.disableCurrentSite()
        #expect(model.siteMessage != nil)

        model.setSite(watch, blocked: false)
        #expect(model.siteRows.map(\.isBlocked) == [false])
        #expect(model.siteMessage == nil)

        model.setSite(watch, blocked: true)
        #expect(model.siteRows.map(\.isBlocked) == [true])
    }

    @Test("Nothing can be removed without a selection")
    func nothingToRemoveWithoutSelection() {
        let settings = makeSettings()
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        settings.addSite(example)
        let model = makeModel(settings: settings)

        #expect(!model.canRemoveApp)
        #expect(!model.canRemoveSite)
        model.removeSelectedApp()
        model.removeSelectedSite()
        #expect(model.appRows.count == 1)
        #expect(model.siteRows.count == 1)
    }

    @Test("Removing the selected app removes the entry and clears the selection")
    func removeSelectedApp() {
        let settings = makeSettings()
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        settings.disableApp(photoshop, reservedBundleIdentifiers: [])
        let model = makeModel(settings: settings)
        model.selectedAppID = "com.apple.finder"
        #expect(model.canRemoveApp)

        model.removeSelectedApp()

        #expect(model.appRows.map(\.id) == ["com.adobe.Photoshop"])
        #expect(model.selectedAppID == nil)
        #expect(!model.canRemoveApp)
    }

    @Test("Removing the selected site removes the entry and clears the selection")
    func removeSelectedSite() {
        let settings = makeSettings()
        settings.addSite(example)
        settings.addSite(watch)
        let model = makeModel(settings: settings)
        model.selectedSite = watch
        #expect(model.canRemoveSite)

        model.removeSelectedSite()

        #expect(model.siteRows.map(\.id) == [example])
        #expect(model.selectedSite == nil)
        #expect(!model.canRemoveSite)
    }

    @Test("A selection whose entry vanished cannot be removed")
    func staleSelectionCannotBeRemoved() {
        let settings = makeSettings()
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        settings.addSite(example)
        let model = makeModel(settings: settings)
        model.selectedAppID = "com.apple.finder"
        model.selectedSite = example

        settings.enableApp(bundleIdentifier: "com.apple.finder")
        settings.removeSite(example)

        #expect(!model.canRemoveApp)
        #expect(!model.canRemoveSite)
    }

    @Test("Removing an unselected row keeps the selection")
    func removingOtherRowKeepsSelection() {
        let settings = makeSettings()
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        settings.disableApp(photoshop, reservedBundleIdentifiers: [])
        let model = makeModel(settings: settings)
        model.selectedAppID = "com.adobe.Photoshop"

        model.removeApp(bundleIdentifier: "com.apple.finder")

        #expect(model.selectedAppID == "com.adobe.Photoshop")
    }

    @Test("Blocking a paused app again reports it as blocked again and is not an error")
    func addAppResumesPausedApp() {
        let settings = makeSettings()
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        settings.setAppPaused(bundleIdentifier: "com.apple.finder", paused: true)
        let model = makeModel(settings: settings, picker: FakeApplicationPicker(result: .picked(finder)))

        model.addApp()

        #expect(model.appRows.map(\.isBlocked) == [true])
        #expect(model.appMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.appResumedMessage(name: "Finder"),
            isError: false
        ))
    }

    // MARK: Manual entry

    @Test("Nothing is submitted for an empty input, and no error is shown")
    func submitEmpty() {
        let settings = makeSettings()
        let model = makeModel(settings: settings)
        model.siteInput = "   "

        #expect(!model.canSubmitSiteInput)
        #expect(model.submitSiteInput() == false)
        #expect(model.siteInputError == nil)
        #expect(settings.blockedSites.isEmpty)
    }

    @Test("Typing on clears the error of the previous submit")
    func typingClearsError() {
        let model = makeModel(settings: makeSettings())
        model.siteInput = "exa mple.com"
        #expect(model.submitSiteInput() == false)
        #expect(model.siteInputError != nil)

        model.siteInput = "exa mple.com "
        #expect(model.siteInputError == nil)
    }

    @Test("A scheme typo is reported as an invalid address and stores nothing")
    func schemeTypoSubmit() {
        let settings = makeSettings()
        let model = makeModel(settings: settings)
        model.siteInput = "https:/example.com/docs"
        #expect(model.siteInputPreview == nil)
        #expect(model.submitSiteInput() == false)
        #expect(model.siteInputError == "Das ist keine gültige Domain oder Adresse.")
        #expect(settings.blockedSites.isEmpty)
    }

    @Test("Invalid input shows the matching German error and stores nothing")
    func submitInvalid() {
        let settings = makeSettings()
        let model = makeModel(settings: settings)

        model.siteInput = "exa mple.com"
        #expect(model.submitSiteInput() == false)
        #expect(model.siteInputError == "Das ist keine gültige Domain oder Adresse.")

        model.siteInput = "ftp://example.com"
        #expect(model.submitSiteInput() == false)
        #expect(model.siteInputError == "Nur Adressen mit http:// oder https:// sind möglich.")

        model.siteInput = "example.com/" + String(repeating: "a", count: BlockedSite.maximumPathLength + 1)
        #expect(model.submitSiteInput() == false)
        #expect(model.siteInputError == "Der Link ist zu lang.")

        #expect(settings.blockedSites.isEmpty)
    }

    @Test("A domain is stored, reported and the field is cleared")
    func submitDomain() {
        let settings = makeSettings()
        let model = makeModel(settings: settings)
        model.siteInput = "https://www.Example.com/"

        #expect(model.submitSiteInput() == true)

        #expect(settings.blockedSites == [BlockedSiteEntry(site: example)])
        #expect(model.siteMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.siteAddedMessage("example.com"),
            isError: false
        ))
        #expect(model.siteInput.isEmpty)
        #expect(model.siteInputError == nil)
    }

    @Test("A URL with a path is stored as a link and reported with host and path")
    func submitLink() {
        let settings = makeSettings()
        let model = makeModel(settings: settings)
        model.siteInput = "https://www.youtube.com/watch?v=abc"

        #expect(model.submitSiteInput() == true)

        #expect(settings.blockedSites == [BlockedSiteEntry(site: watch)])
        #expect(model.siteMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.siteAddedMessage("youtube.com/watch"),
            isError: false
        ))
    }

    @Test("An entry that is already covered closes the field with an info message")
    func submitCovered() {
        let settings = makeSettings()
        settings.addSite(example)
        let model = makeModel(settings: settings)
        model.siteInput = "example.com/docs"

        #expect(model.submitSiteInput() == true)

        #expect(settings.blockedSites == [BlockedSiteEntry(site: example)])
        #expect(model.siteMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.siteAlreadyMessage("example.com/docs"),
            isError: false
        ))
    }

    @Test("A paused entry that is entered again is switched back on")
    func submitResumes() {
        let settings = makeSettings()
        settings.addSite(example)
        settings.setSitePaused(example, paused: true)
        let model = makeModel(settings: settings)
        model.siteInput = "example.com"

        #expect(model.submitSiteInput() == true)

        #expect(settings.blockedSites == [BlockedSiteEntry(site: example)])
        #expect(model.siteMessage == BlockedSettingsModel.Message(
            text: BlockedSettingsModel.siteResumedMessage("example.com"),
            isError: false
        ))
    }

    @Test("The preview names a domain with its subdomains and a link with the pages below it")
    func preview() {
        let model = makeModel(settings: makeSettings())

        model.siteInput = "https://www.example.com"
        #expect(model.siteInputPreview == "Domain example.com mit allen Subdomains")

        model.siteInput = "youtube.com/watch?v=abc"
        #expect(model.siteInputPreview == "Link youtube.com/watch und die Seiten darunter")

        model.siteInput = ""
        #expect(model.siteInputPreview == nil)

        model.siteInput = "not a host"
        #expect(model.siteInputPreview == nil)
    }

    @Test("Beginning a new input clears the text and an earlier error")
    func beginSiteInputClears() {
        let model = makeModel(settings: makeSettings())
        model.siteInput = "exa mple.com"
        _ = model.submitSiteInput()
        #expect(model.siteInputError != nil)

        model.beginSiteInput()

        #expect(model.siteInput.isEmpty)
        #expect(model.siteInputError == nil)
    }

    @Test("Any non-blank input can be submitted")
    func canSubmit() {
        let model = makeModel(settings: makeSettings())
        #expect(!model.canSubmitSiteInput)
        model.siteInput = " a "
        #expect(model.canSubmitSiteInput)
    }

    @Test("Only invisible characters cannot be submitted, so the Add button stays off")
    func invisibleOnlyCannotSubmit() {
        let model = makeModel(settings: makeSettings())
        for text in ["\u{200B}", "\u{FEFF}", "\u{00A0} "] {
            model.siteInput = text
            #expect(!model.canSubmitSiteInput, "text: \(text.unicodeScalars.map(\.value))")
        }
    }

    @Test("Pausing a selected row keeps it selected, an unknown site does nothing")
    func pausingKeepsSelection() {
        let settings = makeSettings()
        settings.addSite(watch)
        let model = makeModel(settings: settings)
        model.selectedSite = watch
        model.setSite(watch, blocked: false)
        #expect(model.selectedSite == watch)

        let other = BlockedSite(host: "unknown.org")!
        model.setSite(other, blocked: false)
        #expect(model.siteRows.count == 1)
        #expect(model.siteMessage == nil)
    }

    @Test("Removing an app clears the selection whatever the case of the identifier")
    func removeAppCaseInsensitive() {
        let settings = makeSettings()
        let model = makeModel(settings: settings)
        model.selectedAppID = "com.apple.finder"
        model.removeApp(bundleIdentifier: "COM.APPLE.FINDER")
        #expect(model.selectedAppID == nil)
    }

    @Test("A full list shows its own error for typed and current sites and the HUD says so")
    func fullListMessage() {
        let settings = makeSettings()
        for index in 0..<GestoSettings.maximumBlockedSites {
            settings.addSite(BlockedSite(host: "h\(index).com")!)
        }
        let model = makeModel(settings: settings)
        model.siteInput = "new.com"
        #expect(model.submitSiteInput() == true)
        #expect(model.siteMessage == BlockedSettingsModel.Message(text: BlockedSettingsModel.siteLimitMessage, isError: true))
        #expect(settings.blockedSites.count == GestoSettings.maximumBlockedSites)
        #expect(BlockedSettingsModel.hudText(for: .limitReached) == "Liste der gesperrten Websites ist voll")
    }

    // MARK: Icons and texts

    @Test("Icons load only when one is asked for")
    func iconsLoadLazily() {
        var loaded: [String] = []
        let icons = LauncherIconCache(loadIcon: { identifier in
            loaded.append(identifier)
            return NSImage()
        }, fallbackIcon: { NSImage() })
        let settings = makeSettings()
        settings.disableApp(finder, reservedBundleIdentifiers: [])
        let model = makeModel(settings: settings, icons: icons)

        _ = model.appRows
        #expect(loaded.isEmpty)

        _ = model.icon(for: finder)
        #expect(loaded == ["com.apple.finder"])
    }

    @Test("The accessibility label of a switch names the entry")
    func toggleLabel() {
        #expect(BlockedSettingsModel.toggleAccessibilityLabel("Finder") == "Finder sperren")
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(BlockedSettingsModel.emptyAppsText == "No blocked apps.")
            #expect(BlockedSettingsModel.currentSiteTitle == "Current Page")
            #expect(BlockedSettingsModel.toggleAccessibilityLabel("Safari") == "Block Safari")
            #expect(BlockedSettingsModel.siteAddedMessage("example.com") == "Gestures disabled on example.com.")
            #expect(BlockedSettingsModel.hudText(for: .added(host: "example.com")) == "Gestures disabled on example.com")
        }
    }
}
