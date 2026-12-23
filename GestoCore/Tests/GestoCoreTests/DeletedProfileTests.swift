import Foundation
import Testing
@testable import GestoCore

@Suite("Deleted profiles")
struct DeletedProfileTests {
    private let base = BundledProfileBase(ActionProfile(
        bundleIdentifier: "com.example.browser",
        source: "browser.json",
        bindings: ActionBindings([Gesture(.up): .builtIn(.copy)])
    ))

    private let app = LauncherApp(bundleIdentifier: "com.example.browser", name: "Browser")!
    private let other = LauncherApp(bundleIdentifier: "com.example.editor", name: "Editor")!

    private func deleted() -> GestoSettings {
        var settings = GestoSettings.default
        settings.deleteBundledProfile(base)
        return settings
    }

    private func roundTripped(_ settings: GestoSettings) throws -> GestoSettings {
        GestoSettings.decoded(from: try settings.encodedData())
    }

    private func json(_ settings: GestoSettings) throws -> String {
        String(decoding: try settings.encodedData(), as: UTF8.self)
    }

    @Test func aDeletedProfileIsOffAndEmptyAfterAReload() throws {
        var settings = GestoSettings.default
        settings.setBundledProfileBinding(.builtIn(.paste), for: Gesture(.down), base: base)
        settings.deleteBundledProfile(base)
        let reloaded = try roundTripped(settings)
        #expect(reloaded.isBundledProfileDeleted(base))
        #expect(!reloaded.isBundledProfileEnabled(base))
        #expect(reloaded.appProfiles.first?.bindingOverrides.isEmpty == true)
        #expect(reloaded.bundledActionProfile(base) == nil)
    }

    @Test func theMarkerIsWrittenOnlyWhenSet() throws {
        var settings = GestoSettings.default
        settings.setBundledProfileEnabled(false, base: base)
        #expect(!(try json(settings)).contains("\"deleted\""))
        #expect(try json(deleted()).contains("\"deleted\":true"))
    }

    /// A reader that does not know the marker sees a switched-off profile.
    @Test func olderReadersSeeASwitchedOffProfile() throws {
        #expect(try json(deleted()).contains("\"isEnabled\":false"))
    }

    @Test func theMarkerOverridesTheOtherFields() throws {
        let data = Data(#"""
        {"appProfiles":[{"bundleIdentifier":"com.example.browser","name":"Browser","deleted":true,"isEnabled":true,
        "bindingOverrides":[{"action":"paste","gesture":["down"]}]}]}
        """#.utf8)
        let settings = GestoSettings.decoded(from: data)
        #expect(settings.isBundledProfileDeleted(base))
        #expect(!settings.isBundledProfileEnabled(base))
        #expect(settings.appProfiles.first?.bindingOverrides.isEmpty == true)
    }

    @Test func aMarkerOfAnotherTypeIsNotSet() {
        let data = Data(#"{"appProfiles":[{"bundleIdentifier":"com.example.browser","name":"Browser","deleted":"yes"}]}"#.utf8)
        #expect(!GestoSettings.decoded(from: data).isBundledProfileDeleted(base))
    }

    @Test func switchingItOffAgainChangesNothing() {
        var settings = deleted()
        let before = settings
        settings.setBundledProfileEnabled(false, base: base)
        settings.resetBundledProfileBinding(for: Gesture(.up), base: base)
        #expect(settings == before)
    }

    @Test func switchingItOnRestoresTheDefault() {
        var settings = deleted()
        settings.setBundledProfileEnabled(true, base: base)
        #expect(settings.appProfiles.isEmpty)
    }

    @Test func bindingsCannotBeSetOnADeletedProfile() {
        var settings = deleted()
        let set = settings.setBundledProfileBinding(.builtIn(.paste), for: Gesture(.down), base: base)
        let moved = settings.moveBundledProfileBinding(from: Gesture(.up), to: Gesture(.down), base: base)
        #expect(!set)
        #expect(!moved)
        #expect(settings == deleted())
    }

    @Test func resettingRestoresTheProfile() {
        var settings = deleted()
        settings.resetBundledProfile(base)
        #expect(!settings.isBundledProfileDeleted(base))
        #expect(settings.isBundledProfileEnabled(base))
    }

    @Test func anOrphanedMarkerIsNotAProfileAndCanBeReplaced() {
        var settings = deleted()
        #expect(settings.appProfileActionProfiles().isEmpty)
        let added = settings.addAppProfile(app, reservedBundleIdentifiers: [])
        #expect(added)
        #expect(settings.appProfiles.count == 1)
        #expect(settings.appProfiles.first?.isDeleted == false)
    }

    @Test func aShortcutCanBeDeletedWhileAProfileIsDeleted() {
        var settings = deleted()
        settings.addUserShortcut(title: "K", keys: KeyCombination(key: "k", modifiers: .control)!, id: "k")
        let removed = settings.removeUserShortcut(id: "k")
        #expect(removed)
        #expect(settings.isBundledProfileDeleted(base))
    }

    @Test func creatingADeletedBundledProfileRestoresIt() {
        var settings = deleted()
        let result = settings.createAppProfile(
            LauncherApp(bundleIdentifier: "COM.EXAMPLE.BROWSER", name: "x")!, bundled: [base])
        #expect(result == .restored(bundleIdentifier: "com.example.browser"))
        #expect(settings.appProfiles.isEmpty)
    }

    @Test func creatingAnExistingProfileSaysSo() {
        var settings = GestoSettings.default
        #expect(settings.createAppProfile(app, bundled: [base]) == .alreadyExists(bundleIdentifier: "com.example.browser"))
        #expect(settings.createAppProfile(other, bundled: [base]) == .created(bundleIdentifier: "com.example.editor"))
        #expect(settings.createAppProfile(other, bundled: [base]) == .alreadyExists(bundleIdentifier: "com.example.editor"))
        #expect(settings.appProfiles.map(\.bundleIdentifier) == ["com.example.editor"])
    }

    @Test func creatingAProfileWithoutABaseReplacesAnOrphanedMarker() {
        var settings = deleted()
        #expect(settings.createAppProfile(app, bundled: []) == .created(bundleIdentifier: "com.example.browser"))
        #expect(settings.appProfiles.first?.isDeleted == false)
    }
}
