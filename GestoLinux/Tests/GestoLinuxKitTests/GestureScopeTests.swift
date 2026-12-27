import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Gesture scope")
struct GestureScopeTests {
    private static let defaults = LinuxActionMap.defaults
    private let scope = GestureScope.global

    private func row(_ gesture: Gesture, _ settings: GestoSettings) -> GestureRow? {
        scope.rows(settings).first { $0.gesture == gesture }
    }

    private func keys(_ key: Character) throws -> KeyCombination {
        try #require(KeyCombination(key: key, modifiers: .control))
    }

    @Test func aRemovedDefaultIsListedWithItsDefaultTitle() throws {
        var settings = GestoSettings.default
        scope.remove(Gesture(.left), in: &settings)
        let removed = try #require(row(Gesture(.left), settings))
        #expect(removed.state == .removed)
        #expect(removed.title == "Zurück")
        #expect(removed.caption == "entfernt – Standard: Zurück")
        #expect(removed.action == nil)
        #expect(removed.canReset)
        #expect(!removed.canRemove)
    }

    @Test func restoringBringsTheDefaultBack() throws {
        var settings = GestoSettings.default
        scope.remove(Gesture(.left), in: &settings)
        scope.reset(Gesture(.left), in: &settings)
        let restored = try #require(row(Gesture(.left), settings))
        #expect(restored.state == .active)
        #expect(restored.caption == nil)
        #expect(!restored.canReset)
        #expect(restored.canRemove)
        #expect(settings.globalBindingOverrides.isEmpty)
    }

    /// The error this fixes: the default was moved, the moved row was reset, and the action was gone and unseen.
    @Test func resettingAMovedDefaultLeavesAVisibleRemovedRow() throws {
        var settings = GestoSettings.default
        let target = Gesture(.up, .up)
        let moved = settings.moveGlobalBinding(from: Gesture(.left), to: target, defaults: Self.defaults)
        #expect(moved)
        scope.reset(target, in: &settings)
        #expect(row(target, settings) == nil)
        #expect(row(Gesture(.left), settings)?.state == .removed)
        scope.reset(Gesture(.left), in: &settings)
        #expect(row(Gesture(.left), settings)?.state == .active)
    }

    @Test func changedAndAddedRowsSayWhatTheyAre() {
        var settings = GestoSettings.default
        settings.setGlobalBinding(.builtIn(.forward), for: Gesture(.left), defaults: Self.defaults)
        settings.setGlobalBinding(.builtIn(.copy), for: Gesture(.up, .up), defaults: Self.defaults)
        #expect(row(Gesture(.left), settings)?.caption == "geändert – Standard: Zurück")
        #expect(row(Gesture(.up, .up), settings)?.caption == "hinzugefügt")
        #expect(row(Gesture(.up, .up), settings)?.canReset == true)
    }

    @Test func aRemovedRowIsFoundByTheSearch() {
        var settings = GestoSettings.default
        scope.remove(Gesture(.left), in: &settings)
        let found = GesturesPaneModel.rows(settings, defaults: Self.defaults, matching: GestureSearchQuery("Zurück"))
        #expect(found.contains { $0.gesture == Gesture(.left) })
    }

    @Test func removingTheLastUseDropsTheShortcut() throws {
        var settings = GestoSettings.default
        settings.addUserShortcut(title: "Mine", keys: try keys("k"), id: "k")
        settings.setGlobalBinding(.userShortcut(id: "k"), for: Gesture(.up, .up), defaults: Self.defaults)
        settings.setGlobalBinding(.userShortcut(id: "k"), for: Gesture(.down, .down), defaults: Self.defaults)
        scope.remove(Gesture(.up, .up), in: &settings)
        #expect(settings.userShortcuts.map(\.id) == ["k"])
        scope.remove(Gesture(.down, .down), in: &settings)
        #expect(settings.userShortcuts.isEmpty)
    }

    @Test func aShortcutThatWasUnusedBeforeStays() throws {
        var settings = GestoSettings.default
        settings.addUserShortcut(title: "Unused", keys: try keys("u"), id: "u")
        scope.remove(Gesture(.left), in: &settings)
        #expect(settings.userShortcuts.map(\.id) == ["u"])
    }

    // MARK: Profiles

    private func firefox() throws -> BundledProfileBase {
        try #require(
            try ProfileCatalog.load(LinuxProfilesTests.files(), global: Self.defaults).catalog.profiles
                .map { BundledProfileBase($0) }.first { $0.bundleIdentifier == "firefox" })
    }

    @Test func aBundledProfileListsItsGesturesWithoutSwitches() throws {
        let scope = GestureScope.bundledProfile(try firefox())
        let rows = scope.rows(.default)
        let previous = try #require(rows.first { $0.gesture == Gesture(.up, .left) })
        #expect(previous.title == "Previous Tab")
        #expect(previous.action == nil)
        #expect(previous.state == .active)
        #expect(previous.canRemove)
        #expect(!previous.canReset)
    }

    @Test func aTemplateCanBeActivated() throws {
        let base = try firefox()
        let scope = GestureScope.bundledProfile(base)
        var settings = GestoSettings.default
        let template = Gesture(.down, .left)
        let before = try #require(scope.rows(settings).first { $0.gesture == template })
        #expect(before.state == .template)
        #expect(before.caption == "Vorlage: Stop Loading (aus)")
        let activated = scope.activateTemplate(template, in: &settings)
        #expect(activated)
        #expect(scope.rows(settings).first { $0.gesture == template }?.state == .active)
    }

    @Test func removingAndRestoringABundledGesture() throws {
        let scope = GestureScope.bundledProfile(try firefox())
        var settings = GestoSettings.default
        scope.remove(Gesture(.up, .left), in: &settings)
        let removed = try #require(scope.rows(settings).first { $0.gesture == Gesture(.up, .left) })
        #expect(removed.state == .removed)
        #expect(removed.caption == "entfernt – Standard: Previous Tab")
        scope.reset(Gesture(.up, .left), in: &settings)
        #expect(settings.appProfiles.isEmpty)
    }

    @Test func anOwnProfileListsItsBindingsAndRemovesThem() {
        var settings = GestoSettings.default
        settings.createAppProfile(LauncherApp(bundleIdentifier: "org.example.a", name: "A")!, bundled: [])
        let scope = GestureScope.ownProfile(bundleIdentifier: "org.example.a")
        scope.bind(.builtIn(.copy), to: Gesture(.up, .up), in: &settings)
        let rows = scope.rows(settings)
        #expect(rows.map(\.gesture) == [Gesture(.up, .up)])
        #expect(rows.first?.canReset == false)
        scope.remove(Gesture(.up, .up), in: &settings)
        #expect(scope.rows(settings).isEmpty)
    }

    /// The core cannot store a change for an identifier with a space, which only a hand-written JSON file can have.
    @Test func aProfileTheCoreCannotStoreIsNotChangeable() {
        let base = BundledProfileBase(ActionProfile(
            bundleIdentifier: "my app", source: "a.json", bindings: ActionBindings([Gesture(.up): .builtIn(.copy)])))
        let rows = GestureScope.bundledProfile(base).rows(.default)
        #expect(rows.first?.state == .unavailable)
        #expect(rows.first?.canRemove == false)
    }
}
