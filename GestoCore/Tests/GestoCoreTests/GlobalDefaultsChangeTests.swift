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
        #expect(settings.globalReference(for: Self.downRight, defaults: .globalDefaults) == .builtIn(.hideApp))
        #expect(settings.globalReference(for: Self.leftRight, defaults: .globalDefaults) == .builtIn(.closeTab))
        #expect(settings.globalGestures(for: .builtIn(.closeWindow), defaults: .globalDefaults).isEmpty)
    }

    @Test func customisedDownRightStays() {
        let settings = Self.settings(#"{"globalBindingOverrides":[{"gesture":["down","right"],"action":"openSettings"}]}"#)
        #expect(settings.globalBindings(defaults: .globalDefaults).action(for: Self.downRight) == .builtIn(.openSettings))
        #expect(Self.entry(settings, Self.downRight)?.origin == .changed(default: .builtIn(.hideApp)))
    }

    @Test func removedDownRightStaysRemovedAndResetBringsHideAppBack() {
        var settings = Self.settings(#"{"globalBindingOverrides":[{"gesture":["down","right"],"removed":true}]}"#)
        #expect(settings.globalReference(for: Self.downRight, defaults: .globalDefaults) == nil)
        #expect(Self.entry(settings, Self.downRight)?.origin == .removed(default: .builtIn(.hideApp)))
        settings.resetGlobalBinding(for: Self.downRight)
        #expect(settings.globalReference(for: Self.downRight, defaults: .globalDefaults) == .builtIn(.hideApp))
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
        #expect(settings.isActionEnabled(.hideApp))
        let resolver = ActionResolver(
            bindings: settings.globalBindings(defaults: .globalDefaults),
            disabledActions: settings.disabledActions
        )
        #expect(resolver.resolve(Self.downRight) == .enabled(.builtIn(.hideApp)))
    }
}
