import Foundation
import Testing
@testable import GestoCore

@Suite("ProfileCatalog")
struct ProfileCatalogTests {
    private func file(_ name: String) throws -> ProfileFile {
        ProfileFile(name: name, data: try ProfileFixtureFiles.data(name))
    }

    private func inline(_ name: String, identifier: String, gesture: String, action: String) -> ProfileFile {
        let json = #"{"formatVersion": 1, "bundleIdentifier": "\#(identifier)", "bindings": [{"gesture": ["\#(gesture)"], "action": "\#(action)"}]}"#
        return ProfileFile(name: name, data: Data(json.utf8))
    }

    @Test func noFilesMeansGlobal() {
        let result = ProfileCatalog.load([], global: .globalDefaults)
        #expect(result.errors.isEmpty)
        #expect(result.catalog.bindings(forBundleIdentifier: "com.any") == ActionBindings(.globalDefaults))
        #expect(result.catalog.bindings(forBundleIdentifier: nil) == ActionBindings(.globalDefaults))
    }

    @Test func overlaysMatchingProfile() throws {
        let result = ProfileCatalog.load([try file("valid_full.json")], global: .globalDefaults)
        let bindings = result.catalog.bindings(forBundleIdentifier: "com.example.editor")
        #expect(bindings.action(for: Gesture(.up, .left)) == .builtIn(.redo))
        #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
        #expect(bindings.action(for: Gesture(.down)) == .builtIn(.undo))
        #expect(bindings.actions.count == ActionMap.globalDefaults.allReferences.count + 1)
    }

    @Test func matchesCaseInsensitively() throws {
        let result = ProfileCatalog.load([try file("valid_full.json")], global: .globalDefaults)
        #expect(result.catalog.profile(forBundleIdentifier: "COM.EXAMPLE.EDITOR")?.source == "valid_full.json")
        #expect(result.catalog.bindings(forBundleIdentifier: "COM.EXAMPLE.EDITOR").actions.count == ActionMap.globalDefaults.allReferences.count + 1)
    }

    @Test func unknownIdentifierFallsBackToGlobal() throws {
        let result = ProfileCatalog.load([try file("valid_full.json")], global: .globalDefaults)
        #expect(result.catalog.profile(forBundleIdentifier: "com.apple.finder") == nil)
        #expect(result.catalog.bindings(forBundleIdentifier: "com.apple.finder") == ActionBindings(.globalDefaults))
    }

    @Test func firstDuplicateWins() {
        let files = [
            inline("a.json", identifier: "com.x", gesture: "down", action: "undo"),
            inline("b.json", identifier: "COM.X", gesture: "down", action: "redo"),
        ]
        let result = ProfileCatalog.load(files, global: .globalDefaults)
        #expect(result.errors == [ProfileLoadError(
            source: "b.json",
            reason: .duplicateBundleIdentifier(firstSource: "a.json")
        )])
        #expect(result.catalog.profiles.count == 1)
        #expect(result.catalog.bindings(forBundleIdentifier: "com.x").action(for: Gesture(.down)) == .builtIn(.undo))
    }

    @Test func initKeepsFirstOfDuplicateProfilesCaseInsensitively() {
        let first = ActionProfile(
            bundleIdentifier: "com.x",
            source: "a.json",
            bindings: ActionBindings([Gesture(.down): .builtIn(.undo)])
        )
        let second = ActionProfile(
            bundleIdentifier: "COM.X",
            source: "b.json",
            bindings: ActionBindings([Gesture(.down): .builtIn(.redo)])
        )
        let third = ActionProfile(
            bundleIdentifier: "com.y",
            source: "c.json",
            bindings: ActionBindings()
        )
        let catalog = ProfileCatalog(global: .globalDefaults, profiles: [first, second, third])
        #expect(catalog.profiles == [first, third])
        #expect(catalog.profile(forBundleIdentifier: "COM.X") == first)
        #expect(catalog.bindings(forBundleIdentifier: "com.x").action(for: Gesture(.down)) == .builtIn(.undo))
    }

    @Test func rejectedFileDoesNotReserveItsBundleIdentifier() {
        let rejected = ProfileFile(
            name: "a.json",
            data: Data(#"{"formatVersion": 2, "bundleIdentifier": "com.x", "bindings": []}"#.utf8)
        )
        let valid = inline("b.json", identifier: "com.x", gesture: "down", action: "undo")
        let result = ProfileCatalog.load([rejected, valid], global: .globalDefaults)
        #expect(result.errors == [ProfileLoadError(source: "a.json", reason: .unsupportedFormatVersion)])
        #expect(result.catalog.profile(forBundleIdentifier: "com.x")?.source == "b.json")
    }

    @Test func identifiersDifferingByWhitespaceAreDuplicates() {
        let files = [
            inline("a.json", identifier: "com.x", gesture: "down", action: "undo"),
            inline("b.json", identifier: " com.x ", gesture: "down", action: "redo"),
        ]
        let result = ProfileCatalog.load(files, global: .globalDefaults)
        #expect(result.errors == [ProfileLoadError(
            source: "b.json",
            reason: .duplicateBundleIdentifier(firstSource: "a.json")
        )])
    }

    @Test func unreadableFileIsReported() {
        let result = ProfileCatalog.load([ProfileFile(name: "x.json", data: nil)], global: .globalDefaults)
        #expect(result.errors == [ProfileLoadError(source: "x.json", reason: .unreadableFile)])
        #expect(result.catalog.profiles.isEmpty)
    }

    @Test func collectsErrorsInFileOrder() throws {
        let result = ProfileCatalog.load(
            [try file("invalid_json.json"), try file("invalid_entries.json")],
            global: .globalDefaults
        )
        #expect(result.errors.first?.source == "invalid_json.json")
        #expect(result.errors.dropFirst().count == 22)
        #expect(result.errors.dropFirst().allSatisfy { $0.source == "invalid_entries.json" })
        #expect(result.catalog.profile(forBundleIdentifier: "com.example.broken") != nil)
    }

    // MARK: - replacingGlobal (system function gestures, issue #25)

    private let editor = "com.example.editor"

    @Test func replacingGlobalKeepsTheProfilesAndAddsTheNewGlobalGesture() throws {
        let result = ProfileCatalog.load([try file("valid_full.json")], global: .globalDefaults)
        let global = ActionBindings.global(defaults: .globalDefaults, systemFunctions: [.volumeUp: Gesture(.up)])
        let replaced = result.catalog.replacingGlobal(global)
        #expect(replaced.profiles == result.catalog.profiles)
        #expect(replaced.bindings(forBundleIdentifier: nil).action(for: Gesture(.up)) == .system(.volumeUp))
        // The profile's app gets the system gesture too, as long as the profile does not bind it.
        #expect(replaced.bindings(forBundleIdentifier: editor).action(for: Gesture(.up)) == .system(.volumeUp))
        #expect(replaced.bindings(forBundleIdentifier: editor).action(for: Gesture(.down)) == .builtIn(.undo))
    }

    @Test func aProfileStillOverridesASystemGestureWithTheSameKey() throws {
        let result = ProfileCatalog.load([try file("valid_full.json")], global: .globalDefaults)
        // valid_full.json binds ↓↑ to a custom shortcut; overriding ↓↑ in global system bindings is replaced by the profile.
        let global = ActionBindings(ActionMap([Gesture(.left): .back])).overlaid(with: ActionBindings([Gesture(.down, .up): .system(.missionControl)]))
        let replaced = result.catalog.replacingGlobal(global)
        #expect(replaced.bindings(forBundleIdentifier: nil).action(for: Gesture(.down, .up)) == .system(.missionControl))
        if case .custom? = replaced.bindings(forBundleIdentifier: editor).action(for: Gesture(.down, .up)) {
        } else {
            Issue.record("the profile binding must win in its app")
        }
    }

    @Test func buildingFromGlobalBindingsEqualsBuildingFromTheMap() throws {
        let fromMap = ProfileCatalog(global: ActionMap.globalDefaults)
        let fromBindings = ProfileCatalog(global: ActionBindings(.globalDefaults))
        #expect(fromMap == fromBindings)
    }
}

@Suite("ProfileCatalog bundled and user profiles")
struct ProfileCatalogBundledUserTests {
    private func profile(_ id: String, source: String, _ bindings: [Gesture: BoundAction]) -> ActionProfile {
        ActionProfile(bundleIdentifier: id, source: source, bindings: ActionBindings(bindings))
    }

    @Test func bundledWinsOverUserForSameIdentifier() {
        let bundled = profile("com.apple.finder", source: "com.apple.finder.json", [Gesture(.down): .builtIn(.undo)])
        let user = profile("com.apple.FINDER", source: "settings", [Gesture(.down): .builtIn(.redo)])
        let catalog = ProfileCatalog(global: ActionBindings(.globalDefaults), bundled: [bundled], user: [user])
        #expect(catalog.profile(forBundleIdentifier: "com.apple.finder")?.source == "com.apple.finder.json")
    }

    @Test func userProfileIsOverlaidOnGlobals() {
        let user = profile("com.apple.Safari", source: "settings", [Gesture(.down, .up): .builtIn(.undo)])
        let catalog = ProfileCatalog(global: ActionBindings(.globalDefaults), bundled: [], user: [user])
        let bindings = catalog.bindings(forBundleIdentifier: "com.apple.Safari")
        #expect(bindings.action(for: Gesture(.down, .up)) == .builtIn(.undo))
        #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
    }

    @Test func bundledComeBeforeUser() {
        let bundled = profile("com.microsoft.VSCode", source: "vscode.json", [:])
        let user = profile("com.apple.Safari", source: "settings", [:])
        let catalog = ProfileCatalog(global: ActionBindings(.globalDefaults), bundled: [bundled], user: [user])
        #expect(catalog.profiles.map(\.bundleIdentifier) == ["com.microsoft.VSCode", "com.apple.Safari"])
    }

    @Test func templatesAreNotOverlaid() {
        let json = Data("""
        {"formatVersion": 1, "bundleIdentifier": "com.example.browser", "bindings": [
          {"gesture": ["left"], "action": "undo", "enabled": false}
        ]}
        """.utf8)
        let result = ProfileCatalog.load([ProfileFile(name: "b.json", data: json)], global: .globalDefaults)
        #expect(result.errors.isEmpty)
        let bindings = result.catalog.bindings(forBundleIdentifier: "com.example.browser")
        #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
    }
}
