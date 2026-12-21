import Foundation
import Testing
@testable import GestoCore

/// Pins what happens to stored settings when the global defaults change: ←→ closes tabs and ↓→
/// hides the app instead of closing the window. Stored overrides are only a diff against
/// `ActionMap.globalDefaults`, so no migration code exists; these tests keep it that way.
@Suite("Global defaults: close tab and hide app")
struct GlobalDefaultsChangeTests {
    private static let downRight = Gesture(.down, .right)
    private static let leftRight = Gesture(.left, .right)

    private static func settings(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    private static func entry(_ settings: GestoSettings, _ gesture: Gesture) -> GlobalBindingEntry? {
        settings.globalBindingEntries(defaults: .globalDefaults).first { $0.gesture == gesture }
    }

    @Test func untouchedSettingsGetTheNewMap() {
        let settings = Self.settings(#"{"globalBindingOverrides":[]}"#)
        #expect(settings.globalReference(for: Self.downRight, defaults: .globalDefaults) == .builtIn(.searchMenu))
        #expect(settings.globalReference(for: Self.leftRight, defaults: .globalDefaults) == .builtIn(.closeTab))
        #expect(settings.globalGestures(for: .builtIn(.closeWindow), defaults: .globalDefaults).isEmpty)
    }

    @Test func customisedDownRightStays() {
        let settings = Self.settings(#"{"globalBindingOverrides":[{"gesture":["down","right"],"action":"openSettings"}]}"#)
        #expect(settings.globalBindings(defaults: .globalDefaults).action(for: Self.downRight) == .builtIn(.openSettings))
        #expect(Self.entry(settings, Self.downRight)?.origin == .changed(default: .builtIn(.searchMenu)))
    }

    @Test func removedDownRightStaysRemovedAndResetBringsHideAppBack() {
        var settings = Self.settings(#"{"globalBindingOverrides":[{"gesture":["down","right"],"removed":true}]}"#)
        #expect(settings.globalReference(for: Self.downRight, defaults: .globalDefaults) == nil)
        #expect(Self.entry(settings, Self.downRight)?.origin == .removed(default: .builtIn(.searchMenu)))
        settings.resetGlobalBinding(for: Self.downRight)
        #expect(settings.globalReference(for: Self.downRight, defaults: .globalDefaults) == .builtIn(.searchMenu))
    }

    @Test func userBindingOnLeftRightWins() {
        let settings = Self.settings(#"{"globalBindingOverrides":[{"gesture":["left","right"],"action":"undo"}]}"#)
        #expect(settings.globalBindings(defaults: .globalDefaults).action(for: Self.leftRight) == .builtIn(.undo))
        #expect(Self.entry(settings, Self.leftRight)?.origin == .changed(default: .builtIn(.closeTab)))
    }

    @Test func closeWindowOverrideStillDecodesAndRoundTrips() throws {
        let gesture = Gesture(.right, .down, .right)
        let settings = Self.settings(#"{"globalBindingOverrides":[{"gesture":["right","down","right"],"action":"closeWindow"}]}"#)
        #expect(settings.globalBindingOverrides[gesture] == .bound(.builtIn(.closeWindow)))
        #expect(Self.entry(settings, gesture)?.origin == .added)
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json.contains(#""action":"closeWindow""#))
    }

    @Test func rebindingDownRightToCloseWindowIsStored() {
        var settings = GestoSettings.default
        settings.setGlobalBinding(.builtIn(.closeWindow), for: Self.downRight, defaults: .globalDefaults)
        #expect(settings.globalBindingOverrides[Self.downRight] == .bound(.builtIn(.closeWindow)))
    }

    @Test func disabledCloseWindowLeavesHideAppOn() {
        let settings = Self.settings(#"{"disabledActions":["closeWindow"]}"#)
        #expect(settings.isActionEnabled(.searchMenu))
        let resolver = ActionResolver(
            bindings: settings.globalBindings(defaults: .globalDefaults),
            disabledActions: settings.disabledActions
        )
        #expect(resolver.resolve(Self.downRight) == .enabled(.builtIn(.searchMenu)))
    }

    // MARK: - One-time carry-over of the "close window" switch to "close tab"

    @Test func disabledCloseWindowCarriesOverToCloseTab() {
        let settings = Self.settings(#"{"disabledActions":["closeWindow"]}"#)
        #expect(!settings.isActionEnabled(.closeTab))
        let resolver = ActionResolver(
            bindings: settings.globalBindings(defaults: .globalDefaults),
            disabledActions: settings.disabledActions
        )
        #expect(resolver.resolve(Self.leftRight) == .disabled(.closeTab))
    }

    @Test func enabledCloseWindowLeavesCloseTabOn() {
        let settings = Self.settings(#"{"disabledActions":["undo"]}"#)
        #expect(settings.isActionEnabled(.closeTab))
    }

    @Test func carryOverRunsOnlyOnce() throws {
        var settings = Self.settings(#"{"disabledActions":["closeWindow"]}"#)
        #expect(!settings.isActionEnabled(.closeTab))
        // The user switches "Tab schließen" back on; "Fenster schließen" stays disabled and must not
        // switch it off again on the next load.
        settings.setAction(.closeTab, enabled: true)
        let reloaded = GestoSettings.decoded(from: try settings.encodedData())
        #expect(reloaded.isActionEnabled(.closeTab))
        #expect(!reloaded.isActionEnabled(.closeWindow))
    }

    @Test func markerIsAlwaysWritten() throws {
        let json = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        #expect(json.contains(#""closeTabSwitchMigrated":true"#))
    }

    @Test func existingMarkerSuppressesTheCarryOver() {
        let settings = Self.settings(#"{"closeTabSwitchMigrated":true,"disabledActions":["closeWindow"]}"#)
        #expect(settings.isActionEnabled(.closeTab))
    }

    // MARK: - Reopen closed tab

    @Test func rightLeftReopensTheClosedTabByDefault() {
        let settings = Self.settings(#"{"globalBindingOverrides":[]}"#)
        #expect(settings.globalReference(for: Gesture(.right, .left), defaults: .globalDefaults) == .builtIn(.reopenTab))
        // The neighbours stay as they were.
        #expect(settings.globalReference(for: Gesture(.right), defaults: .globalDefaults) == .builtIn(.forward))
        #expect(settings.globalReference(for: Gesture(.right, .left, .up), defaults: .globalDefaults) == .builtIn(.openHelp))
    }
}

/// ↓→↓ opens the function menu by default; stored user and profile bindings keep precedence (issue #320).
@Suite("Global defaults: function menu")
struct FunctionMenuDefaultsTests {
    private static let downRightDown = Gesture(.down, .right, .down)

    private static func settings(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    @Test func untouchedSettingsGetFunctionMenuOnDownRightDown() {
        let settings = Self.settings(#"{"globalBindingOverrides":[]}"#)
        #expect(settings.globalReference(for: Self.downRightDown, defaults: .globalDefaults) == .builtIn(.appFunctionMenu))
    }

    @Test func userBindingOnDownRightDownWins() {
        let settings = Self.settings(#"{"globalBindingOverrides":[{"gesture":["down","right","down"],"action":"copy"}]}"#)
        #expect(settings.globalBindings(defaults: .globalDefaults).action(for: Self.downRightDown) == .builtIn(.copy))
        let entry = settings.globalBindingEntries(defaults: .globalDefaults).first { $0.gesture == Self.downRightDown }
        #expect(entry?.origin == .changed(default: .builtIn(.appFunctionMenu)))
    }

    @Test func removedDownRightDownStaysRemoved() {
        let settings = Self.settings(#"{"globalBindingOverrides":[{"gesture":["down","right","down"],"removed":true}]}"#)
        #expect(settings.globalReference(for: Self.downRightDown, defaults: .globalDefaults) == nil)
    }

    @Test func disabledFunctionMenuSurvivesRoundTrip() throws {
        let settings = Self.settings(#"{"disabledActions":["appFunctionMenu"]}"#)
        #expect(settings.isActionEnabled(.appFunctionMenu) == false)
        let decoded = GestoSettings.decoded(from: try settings.encodedData())
        #expect(decoded.isActionEnabled(.appFunctionMenu) == false)
    }
}
