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
        #expect(bindings.actions.count == 8)
    }

    @Test func matchesCaseInsensitively() throws {
        let result = ProfileCatalog.load([try file("valid_full.json")], global: .globalDefaults)
        #expect(result.catalog.profile(forBundleIdentifier: "COM.EXAMPLE.EDITOR")?.source == "valid_full.json")
        #expect(result.catalog.bindings(forBundleIdentifier: "COM.EXAMPLE.EDITOR").actions.count == 8)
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
}
