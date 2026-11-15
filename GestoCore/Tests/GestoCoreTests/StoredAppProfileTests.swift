import Foundation
import Testing
@testable import GestoCore

@Suite("Stored app profiles")
struct StoredAppProfileTests {
    private func decode(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    private func profile(_ id: String, _ name: String = "App") -> StoredAppProfile {
        StoredAppProfile(bundleIdentifier: id, name: name)!
    }

    @Test("an invalid bundle identifier gives nil")
    func invalidBundleIdentifier() {
        #expect(StoredAppProfile(bundleIdentifier: "", name: "X") == nil)
        #expect(StoredAppProfile(bundleIdentifier: "com.a b", name: "X") == nil)
    }

    @Test("an empty or control-character name falls back to the bundle identifier")
    func badNameFallsBack() {
        #expect(StoredAppProfile(bundleIdentifier: "com.a", name: "   ")?.name == "com.a")
        #expect(StoredAppProfile(bundleIdentifier: "com.a", name: "A\u{0007}B")?.name == "com.a")
    }

    @Test("a long name is truncated to 255 characters")
    func longNameIsTruncated() {
        let long = String(repeating: "a", count: 300)
        #expect(StoredAppProfile(bundleIdentifier: "com.a", name: long)?.name.count == LauncherApp.maximumLength)
    }

    @Test("an empty gesture is dropped")
    func emptyGestureIsDropped() {
        let p = StoredAppProfile(bundleIdentifier: "com.a", name: "A", bindingOverrides: [Gesture([]): .removed])
        #expect(p?.bindingOverrides.isEmpty == true)
    }

    @Test("profiles round-trip")
    func roundTrip() throws {
        let settings = GestoSettings(appProfiles: [
            StoredAppProfile(bundleIdentifier: "com.a", name: "A", bindingOverrides: [
                Gesture(.up): .bound(.builtIn(.undo)),
            ])!,
        ])
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("a missing, null or non-array appProfiles gives an empty list")
    func missingOrWrongShapeGivesEmpty() {
        #expect(decode("{}").appProfiles.isEmpty)
        #expect(decode(#"{"appProfiles":null}"#).appProfiles.isEmpty)
        #expect(decode(#"{"appProfiles":{}}"#).appProfiles.isEmpty)
    }

    @Test("a non-object element is dropped and the others stay")
    func nonObjectElementDropped() {
        let settings = decode(#"{"appProfiles":[42,{"bundleIdentifier":"com.a","name":"A"}]}"#)
        #expect(settings.appProfiles.map(\.bundleIdentifier) == ["com.a"])
    }

    @Test("an element with an invalid bundle identifier is dropped")
    func invalidBundleIdentifierDropped() {
        let settings = decode(#"{"appProfiles":[{"bundleIdentifier":"bad id"},{"bundleIdentifier":"com.a"}]}"#)
        #expect(settings.appProfiles.map(\.bundleIdentifier) == ["com.a"])
    }

    @Test("a non-string name becomes the bundle identifier")
    func nonStringNameBecomesIdentifier() {
        let settings = decode(#"{"appProfiles":[{"bundleIdentifier":"com.a","name":5}]}"#)
        #expect(settings.appProfiles.first?.name == "com.a")
    }

    @Test("missing or non-array bindingOverrides keep the profile empty")
    func missingOverridesKeepProfile() {
        let missing = decode(#"{"appProfiles":[{"bundleIdentifier":"com.a","name":"A"}]}"#)
        #expect(missing.appProfiles.first?.bindingOverrides == [:])
        let wrong = decode(#"{"appProfiles":[{"bundleIdentifier":"com.a","name":"A","bindingOverrides":"x"}]}"#)
        #expect(wrong.appProfiles.count == 1)
        #expect(wrong.appProfiles.first?.bindingOverrides == [:])
    }

    @Test("an invalid override entry is dropped and the valid one kept")
    func invalidOverrideDropped() {
        let json = #"""
        {"appProfiles":[{"bundleIdentifier":"com.a","name":"A","bindingOverrides":[
          {"gesture":["down","down"],"action":"undo"},
          {"gesture":["up"],"action":"redo"}
        ]}]}
        """#
        let overrides = decode(json).appProfiles.first?.bindingOverrides
        #expect(overrides == [Gesture(.up): .bound(.builtIn(.redo))])
    }

    @Test("a repeated bundle identifier keeps the first, case-insensitively, when decoding")
    func repeatedIdentifierDecoding() {
        let json = #"""
        {"appProfiles":[
          {"bundleIdentifier":"com.A","name":"First"},
          {"bundleIdentifier":"com.a","name":"Second"}
        ]}
        """#
        let profiles = decode(json).appProfiles
        #expect(profiles.map(\.name) == ["First"])
    }

    @Test("a repeated bundle identifier keeps the first in the initializer")
    func repeatedIdentifierInit() {
        let settings = GestoSettings(appProfiles: [profile("com.A", "First"), profile("com.a", "Second")])
        #expect(settings.appProfiles.map(\.name) == ["First"])
    }

    @Test("removed entries survive a round trip")
    func removedEntriesSurvive() throws {
        let settings = GestoSettings(appProfiles: [
            StoredAppProfile(bundleIdentifier: "com.a", name: "A", bindingOverrides: [Gesture(.up): .removed])!,
        ])
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("encoded keys are sorted and overrides follow hint order")
    func encodedShape() throws {
        let overrides: [Gesture: BindingOverride] = [
            Gesture(.left): .bound(.builtIn(.back)),
            Gesture(.down): .bound(.builtIn(.undo)),
        ]
        let settings = GestoSettings(appProfiles: [
            StoredAppProfile(bundleIdentifier: "com.a", name: "A", bindingOverrides: overrides)!,
        ])
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json.contains(#""appProfiles":[{"bindingOverrides":["#))
        #expect(json.contains(#""bundleIdentifier":"com.a","name":"A"}]"#))
        let expectedOrder = BindingOverrideCoding.encodedEntries(overrides).map(\.gesture)
        let decodedOrder = decode(json).appProfiles.first.map { BindingOverrideCoding.encodedEntries($0.bindingOverrides).map(\.gesture) }
        #expect(decodedOrder == expectedOrder)
    }

    @Test("a broken appProfiles field leaves other fields intact")
    func brokenFieldKeepsOthers() {
        let settings = decode(#"{"appProfiles":"x","helpBarDurationSeconds":7,"gesturesEnabled":false}"#)
        #expect(settings.appProfiles.isEmpty)
        #expect(settings.helpBarDurationSeconds == 7)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("isEnabled defaults to true")
    func isEnabledDefaultsToTrue() {
        let p = StoredAppProfile(bundleIdentifier: "com.a", name: "A")!
        #expect(p.isEnabled == true)
    }

    @Test("isEnabled: false survives round trip")
    func isEnabledFalseRoundTrip() throws {
        let p = StoredAppProfile(bundleIdentifier: "com.a", name: "A", isEnabled: false)!
        let settings = GestoSettings(appProfiles: [p])
        let data = try settings.encodedData()
        let decoded = GestoSettings.decoded(from: data)
        #expect(decoded.appProfiles.first?.isEnabled == false)
    }

    @Test("encoded JSON omits isEnabled when true, and includes isEnabled: false when false")
    func encodedJSONIncludesIsEnabledFalseOnly() throws {
        let trueSettings = GestoSettings(appProfiles: [StoredAppProfile(bundleIdentifier: "com.a", name: "A", isEnabled: true)!])
        let trueJSON = String(decoding: try trueSettings.encodedData(), as: UTF8.self)
        #expect(!trueJSON.contains("isEnabled"))

        let falseSettings = GestoSettings(appProfiles: [StoredAppProfile(bundleIdentifier: "com.a", name: "A", isEnabled: false)!])
        let falseJSON = String(decoding: try falseSettings.encodedData(), as: UTF8.self)
        #expect(falseJSON.contains(#""isEnabled":false"#))
    }

    @Test("isEnabled falls back to true for missing, null or non-bool values")
    func isEnabledFallback() {
        let missing = decode(#"{"appProfiles":[{"bundleIdentifier":"com.a","name":"A"}]}"#)
        #expect(missing.appProfiles.first?.isEnabled == true)

        let nullValue = decode(#"{"appProfiles":[{"bundleIdentifier":"com.a","name":"A","isEnabled":null}]}"#)
        #expect(nullValue.appProfiles.first?.isEnabled == true)

        let stringValue = decode(#"{"appProfiles":[{"bundleIdentifier":"com.a","name":"A","isEnabled":"no"}]}"#)
        #expect(stringValue.appProfiles.first?.isEnabled == true)
    }

    @Test("activateApp override round-trips in StoredAppProfile")
    func activateAppOverrideRoundTrips() throws {
        let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        let p = StoredAppProfile(
            bundleIdentifier: "com.a",
            name: "A",
            bindingOverrides: [Gesture(.down, .up): .bound(.activateApp(safari))]
        )!
        let settings = GestoSettings(appProfiles: [p])
        let decoded = GestoSettings.decoded(from: try settings.encodedData())
        #expect(decoded == settings)
    }
}
