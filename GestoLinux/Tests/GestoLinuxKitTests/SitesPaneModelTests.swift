import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Sites pane model")
struct SitesPaneModelTests {
    private let example = BlockedSite(host: "example.com")!

    private func settings(adding input: String) -> GestoSettings {
        var settings = GestoSettings.default
        _ = SitesPaneModel.add(input, to: &settings)
        return settings
    }

    /// Shown since the page in front is read (issue #336); the one place that decides it.
    @Test func theTabIsShown() {
        #expect(SitesPaneModel.isTabVisible == true)
    }

    @Test func detectionIsOffByDefaultAndAddingDoesNotSwitchItOn() {
        #expect(GestoSettings.default.linuxSiteBlockingEnabled == false)
        #expect(settings(adding: "example.com").linuxSiteBlockingEnabled == false)
    }

    @Test func rowsNameDomainsAndLinksAndKeepPausedEntries() {
        var settings = GestoSettings.default
        _ = SitesPaneModel.add("https://example.org/news?q=1#top", to: &settings)
        _ = SitesPaneModel.add("example.com", to: &settings)
        SitesPaneModel.setBlocked(&settings, site: example, false)

        let rows = SitesPaneModel.rows(settings)
        #expect(rows.map(\.title) == ["example.com", "example.org/news"])
        #expect(rows.map(\.isBlocked) == [false, true])
        #expect(rows.map(\.detail) == [
            SitesPaneModel.domainDetail,
            SitesPaneModel.linkDetail,
        ])
    }

    @Test func removingAnEntryLeavesTheOthers() {
        var settings = settings(adding: "example.com")
        _ = SitesPaneModel.add("example.org", to: &settings)
        SitesPaneModel.remove(&settings, site: example)
        #expect(SitesPaneModel.rows(settings).map(\.title) == ["example.org"])
    }

    @Test func onlyWebsitesAreTouched() {
        var settings = GestoSettings(disabledApps: [LauncherApp(bundleIdentifier: "com.example.game", name: "Game")!])
        _ = SitesPaneModel.add("example.com", to: &settings)
        SitesPaneModel.remove(&settings, site: example)
        #expect(settings.blockedApps.map(\.app.bundleIdentifier) == ["com.example.game"])
    }

    @Test func addingSaysWhatHappened() {
        var settings = GestoSettings.default
        #expect(SitesPaneModel.add("example.com", to: &settings) == .done(SitesPaneModel.addedMessage("example.com")))
        #expect(SitesPaneModel.add("docs.example.com", to: &settings)
            == .done(SitesPaneModel.coveredMessage("docs.example.com")))
        SitesPaneModel.setBlocked(&settings, site: example, false)
        #expect(SitesPaneModel.add("example.com", to: &settings) == .done(SitesPaneModel.resumedMessage("example.com")))
        #expect(settings.blockedSites.count == 1)
    }

    @Test(arguments: ["", "   ", "not a site", "me@example.com", "https//example.com"])
    func invalidInputIsRefused(_ input: String) {
        var settings = GestoSettings.default
        #expect(SitesPaneModel.add(input, to: &settings) == .rejected(SitesPaneModel.invalidAddressMessage))
        #expect(settings.blockedSites.isEmpty)
    }

    @Test func otherSchemesAndOverlongInputHaveTheirOwnMessage() {
        var settings = GestoSettings.default
        #expect(SitesPaneModel.add("file:///etc/passwd", to: &settings)
            == .rejected(SitesPaneModel.unsupportedSchemeMessage))
        let long = "example.com/" + String(repeating: "a", count: BlockedSiteInput.maximumInputLength)
        #expect(SitesPaneModel.add(long, to: &settings) == .rejected(SitesPaneModel.tooLongMessage))
        #expect(settings.blockedSites.isEmpty)
    }

    @Test func theFullListRefusesAnotherSite() {
        var settings = GestoSettings(
            blockedSites: (0..<GestoSettings.maximumBlockedSites).map {
                BlockedSiteEntry(site: BlockedSite(host: "site\($0).example.com")!)
            }
        )
        #expect(SitesPaneModel.add("example.org", to: &settings) == .rejected(SitesPaneModel.limitMessage))
        #expect(settings.blockedSites.count == GestoSettings.maximumBlockedSites)
    }

    @Test func textsExistInBothLanguages() {
        let texts: () -> [String] = {
            [
                SitesPaneModel.intro, SitesPaneModel.emptyText, SitesPaneModel.footer, SitesPaneModel.addTitle,
                SitesPaneModel.dialogTitle, SitesPaneModel.dialogMessage, SitesPaneModel.inputPlaceholder,
                SitesPaneModel.domainDetail, SitesPaneModel.linkDetail, SitesPaneModel.invalidAddressMessage,
                SitesPaneModel.unsupportedSchemeMessage, SitesPaneModel.tooLongMessage, SitesPaneModel.limitMessage,
                SitesPaneModel.saveFailedMessage, SitesPaneModel.addedMessage("a"), SitesPaneModel.coveredMessage("a"),
                SitesPaneModel.resumedMessage("a"), SitesPaneModel.blockAccessibilityLabel("a"),
                SitesPaneModel.switchTitle, SitesPaneModel.switchHint, SitesPaneModel.browsersNote,
                SitesPaneModel.emptyListHint, SitesPaneModel.restartBrowserMessage, SitesPaneModel.confirmationTitle,
                SitesPaneModel.confirmationMessage, SitesPaneModel.confirmationAction,
                SitesPaneModel.accessibilityUnavailableMessage, SitesPaneModel.enableFailedMessage,
                SitesPaneModel.resetFailedMessage, SitesPaneModel.servicesOffMessage,
            ]
        }
        let german = Localization.$override.withValue(.german) { texts() }
        let english = Localization.$override.withValue(.english) { texts() }
        #expect(zip(german, english).allSatisfy { !$0.0.isEmpty && !$0.1.isEmpty && $0.0 != $0.1 })
        // "Websites" is the same word in both languages.
        #expect(Localization.$override.withValue(.german) { SitesPaneModel.tabTitle }
            == Localization.$override.withValue(.english) { SitesPaneModel.tabTitle })
    }
}
