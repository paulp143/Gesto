import Foundation
import Testing
@testable import GestoCore

@Suite("Disabled apps")
struct DisabledAppsTests {
    private func decode(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    private func app(_ identifier: String, _ name: String) -> LauncherApp {
        LauncherApp(bundleIdentifier: identifier, name: name)!
    }

    @Test("default is empty")
    func defaultIsEmpty() {
        #expect(GestoSettings().disabledApps.isEmpty)
    }

    @Test("missing key takes the default")
    func missingKeyTakesDefault() {
        let settings = decode(#"{"gesturesEnabled":false}"#)
        #expect(settings.disabledApps.isEmpty)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("encoded value round-trips")
    func roundTrip() throws {
        let settings = GestoSettings(disabledApps: [app("com.a", "A"), app("com.b", "B")])
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("encodes in insertion order")
    func encodesInInsertionOrder() throws {
        let settings = GestoSettings(disabledApps: [app("com.b", "B"), app("com.a", "A")])
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json.contains(#""disabledApps":[{"bundleIdentifier":"com.b","name":"B"},{"bundleIdentifier":"com.a","name":"A"}]"#))
    }

    @Test("invalid entries are dropped individually")
    func invalidEntriesDropIndividually() {
        let settings = decode(#"{"disabledApps":[{"bundleIdentifier":"com.a","name":"A"},3,null,{},{"bundleIdentifier":""},{"bundleIdentifier":"a b"}]}"#)
        #expect(settings.disabledApps.map(\.bundleIdentifier) == ["com.a"])
    }

    @Test(
        "mistyped disabledApps takes the default and keeps siblings",
        arguments: [#""x""#, "3", "{}", "null", "true"]
    )
    func mistypedDisabledAppsTakesDefaultAndKeepsSiblings(_ value: String) {
        let settings = decode(#"{"gesturesEnabled":false,"disabledApps":"# + value + "}")
        #expect(settings.disabledApps.isEmpty)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("duplicates keep the first on decode")
    func duplicatesKeepFirstOnDecode() {
        let settings = decode(#"{"disabledApps":[{"bundleIdentifier":"com.a","name":"A1"},{"bundleIdentifier":"COM.A","name":"A2"}]}"#)
        #expect(settings.disabledApps.map(\.name) == ["A1"])
    }

    @Test("duplicates keep the first in init")
    func duplicatesKeepFirstInInit() {
        let settings = GestoSettings(disabledApps: [app("com.a", "A1"), app("COM.A", "A2")])
        #expect(settings.disabledApps.map(\.name) == ["A1"])
    }

    @Test("missing name falls back to the identifier")
    func missingNameFallsBackToIdentifier() {
        let settings = decode(#"{"disabledApps":[{"bundleIdentifier":"com.a"}]}"#)
        #expect(settings.disabledApps.map(\.name) == ["com.a"])
    }

    @Test("disableApp adds once and reports a case-insensitive duplicate")
    func disableAppAddsThenReportsDuplicate() {
        var settings = GestoSettings()
        #expect(settings.disableApp(app("com.a", "A"), reservedBundleIdentifiers: []) == .added)
        #expect(settings.disableApp(app("COM.A", "A"), reservedBundleIdentifiers: []) == .alreadyDisabled)
        #expect(settings.disabledApps.count == 1)
    }

    @Test("disableApp rejects a reserved identifier case-insensitively")
    func disableAppRejectsReserved() {
        var settings = GestoSettings()
        let outcome = settings.disableApp(app("COM.GESTO.APP", "Gesto"), reservedBundleIdentifiers: ["com.gesto.app"])
        #expect(outcome == .reserved)
        #expect(settings.disabledApps.isEmpty)
    }

    @Test("enableApp removes case-insensitively")
    func enableAppIsCaseInsensitive() {
        var settings = GestoSettings(disabledApps: [app("com.a", "A")])
        #expect(settings.enableApp(bundleIdentifier: "COM.A") == true)
        #expect(settings.disabledApps.isEmpty)
        #expect(settings.enableApp(bundleIdentifier: "COM.A") == false)
    }

    @Test("isAppDisabled matches case-insensitively and rejects nil")
    func isAppDisabledMatches() {
        let settings = GestoSettings(disabledApps: [app("com.a", "A")])
        #expect(settings.isAppDisabled(bundleIdentifier: nil) == false)
        #expect(settings.isAppDisabled(bundleIdentifier: "COM.A") == true)
        #expect(settings.isAppDisabled(bundleIdentifier: "com.b") == false)
    }
}

@Suite("Paused apps")
struct PausedAppsTests {
    private func app(_ identifier: String) -> LauncherApp {
        LauncherApp(bundleIdentifier: identifier, name: identifier)!
    }

    private func pausedSettings() -> GestoSettings {
        GestoSettings(blockedApps: [BlockedAppEntry(app: app("com.a"), isPaused: true), BlockedAppEntry(app: app("com.b"))])
    }

    @Test("a paused app does not block, an active one does")
    func pausedDoesNotBlock() {
        let settings = pausedSettings()
        #expect(!settings.isAppDisabled(bundleIdentifier: "com.a"))
        #expect(settings.isAppDisabled(bundleIdentifier: "COM.B"))
    }

    @Test("disableApp makes a paused app active again and keeps the list as it is")
    func disableResumes() {
        var settings = pausedSettings()
        #expect(settings.disableApp(app("COM.A"), reservedBundleIdentifiers: []) == .resumed)
        #expect(settings.isAppDisabled(bundleIdentifier: "com.a"))
        #expect(settings.blockedApps.map(\.app.bundleIdentifier) == ["com.a", "com.b"])
        #expect(settings.blockedApps.map(\.isPaused) == [false, false])
    }

    @Test("disableApp on an active app still reports a duplicate")
    func disableActiveIsDuplicate() {
        var settings = pausedSettings()
        #expect(settings.disableApp(app("com.b"), reservedBundleIdentifiers: []) == .alreadyDisabled)
    }

    @Test("a reserved app is rejected even if it is listed as paused")
    func reservedWinsOverPaused() {
        var settings = pausedSettings()
        #expect(settings.disableApp(app("com.a"), reservedBundleIdentifiers: ["COM.A"]) == .reserved)
        #expect(settings.blockedApps.first?.isPaused == true)
    }

    @Test("setAppPaused pauses and resumes case-insensitively and is idempotent")
    func setAppPaused() {
        var settings = pausedSettings()
        #expect(settings.setAppPaused(bundleIdentifier: "COM.B", true) == true)
        #expect(!settings.isAppDisabled(bundleIdentifier: "com.b"))
        #expect(settings.setAppPaused(bundleIdentifier: "com.b", true) == true)
        #expect(settings.blockedApps.map(\.isPaused) == [true, true])
        #expect(settings.setAppPaused(bundleIdentifier: "com.a", false) == true)
        #expect(settings.isAppDisabled(bundleIdentifier: "com.a"))
    }

    @Test("setAppPaused reports an unknown app")
    func setAppPausedUnknown() {
        var settings = pausedSettings()
        #expect(settings.setAppPaused(bundleIdentifier: "com.unknown", true) == false)
        #expect(settings == pausedSettings())
    }

    @Test("enableApp removes a paused entry too")
    func enableRemovesPaused() {
        var settings = pausedSettings()
        #expect(settings.enableApp(bundleIdentifier: "COM.A") == true)
        #expect(settings.blockedApps.map(\.app.bundleIdentifier) == ["com.b"])
    }
}
