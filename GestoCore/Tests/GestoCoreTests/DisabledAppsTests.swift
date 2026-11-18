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
        let outcome = settings.disableApp(app("COM.PAULP143.GESTO", "Gesto"), reservedBundleIdentifiers: ["com.paulp143.gesto"])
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
