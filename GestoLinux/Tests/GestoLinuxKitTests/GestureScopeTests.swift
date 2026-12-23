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
}
