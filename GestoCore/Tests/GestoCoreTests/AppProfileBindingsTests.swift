import Foundation
import Testing
@testable import GestoCore

@Suite("App profile bindings")
struct AppProfileBindingsTests {
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let reserved = ["com.apple.finder", "com.microsoft.VSCode"]

    private func shortcut(_ id: String) -> UserShortcut {
        UserShortcut(id: id, title: "Reload", keys: KeyCombination(key: "r", modifiers: [.command])!)!
    }

    private func settingsWithSafari() -> GestoSettings {
        var s = GestoSettings()
        s.addAppProfile(safari, reservedBundleIdentifiers: reserved)
        return s
    }

    @Test("adding a profile creates an empty one named after the app")
    func addCreatesEmptyProfile() {
        var s = GestoSettings()
        do { let ok = s.addAppProfile(safari, reservedBundleIdentifiers: reserved); #expect(ok) }
        #expect(s.appProfiles.count == 1)
        #expect(s.appProfiles.first?.name == "Safari")
        #expect(s.appProfiles.first?.bindingOverrides == [:])
    }

    @Test("adding an app with a profile already stored is refused, case-insensitively")
    func addRefusesStored() {
        var s = settingsWithSafari()
        let before = s
        do { let ok = s.addAppProfile(LauncherApp(bundleIdentifier: "com.apple.safari", name: "Other")!, reservedBundleIdentifiers: reserved) == false; #expect(ok) }
        #expect(s == before)
    }

    @Test("adding a bundled app is refused, case-insensitively")
    func addRefusesReserved() {
        var s = GestoSettings()
        let finder = LauncherApp(bundleIdentifier: "com.apple.Finder", name: "Finder")!
        do { let ok = s.addAppProfile(finder, reservedBundleIdentifiers: reserved) == false; #expect(ok) }
        #expect(s.appProfiles.isEmpty)
    }

    @Test("rename trims and applies the new name")
    func renameWorks() {
        var s = settingsWithSafari()
        do { let ok = s.renameAppProfile(bundleIdentifier: "com.apple.Safari", to: "  Browser ") == true; #expect(ok) }
        #expect(s.appProfile(forBundleIdentifier: "com.apple.Safari")?.name == "Browser")
    }

    @Test("rename refuses empty, control-character names and unknown profiles")
    func renameRefusals() {
        var s = settingsWithSafari()
        let before = s
        do { let ok = s.renameAppProfile(bundleIdentifier: "com.apple.Safari", to: "") == false; #expect(ok) }
        do { let ok = s.renameAppProfile(bundleIdentifier: "com.apple.Safari", to: "  ") == false; #expect(ok) }
        do { let ok = s.renameAppProfile(bundleIdentifier: "com.apple.Safari", to: "a\u{0007}") == false; #expect(ok) }
        do { let ok = s.renameAppProfile(bundleIdentifier: "com.unknown", to: "X") == false; #expect(ok) }
        #expect(s == before)
    }

    @Test("renaming to the same name changes nothing")
    func renameSameName() {
        var s = settingsWithSafari()
        let before = s
        do { let ok = s.renameAppProfile(bundleIdentifier: "com.apple.Safari", to: "Safari") == true; #expect(ok) }
        #expect(s == before)
    }

    @Test("removing a profile works and refuses unknown ids")
    func removeWorks() {
        var s = settingsWithSafari()
        do { let ok = s.removeAppProfile(bundleIdentifier: "com.apple.Safari") == true; #expect(ok) }
        #expect(s.appProfiles.isEmpty)
        do { let ok = s.removeAppProfile(bundleIdentifier: "com.apple.Safari") == false; #expect(ok) }
    }

    @Test("setting a binding stores it, nil deletes it and never stores a tombstone")
    func setAndClear() {
        var s = settingsWithSafari()
        do { let ok = s.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari"); #expect(ok) }
        #expect(s.appProfile(forBundleIdentifier: "com.apple.Safari")?.bindingOverrides == [Gesture(.down, .up): .bound(.builtIn(.undo))])
        do { let ok = s.setAppProfileBinding(nil, for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari"); #expect(ok) }
        #expect(s.appProfile(forBundleIdentifier: "com.apple.Safari")?.bindingOverrides == [:])
    }

    @Test("setting a binding refuses an empty gesture, an unknown profile and an unknown shortcut")
    func setRefusals() {
        var s = settingsWithSafari()
        let before = s
        do { let ok = s.setAppProfileBinding(.builtIn(.undo), for: Gesture([]), bundleIdentifier: "com.apple.Safari") == false; #expect(ok) }
        do { let ok = s.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down), bundleIdentifier: "com.unknown") == false; #expect(ok) }
        do { let ok = s.setAppProfileBinding(.userShortcut(id: "missing"), for: Gesture(.down), bundleIdentifier: "com.apple.Safari") == false; #expect(ok) }
        #expect(s == before)
    }

    @Test("a gesture bound globally can be bound in a profile")
    func globalGestureAllowed() {
        var s = settingsWithSafari()
        do { let ok = s.setAppProfileBinding(.builtIn(.redo), for: Gesture(.left), bundleIdentifier: "com.apple.Safari"); #expect(ok) }
        #expect(s.appProfileReference(for: Gesture(.left), bundleIdentifier: "com.apple.Safari") == .builtIn(.redo))
    }

    @Test("moving a profile binding works")
    func moveWorks() {
        var s = settingsWithSafari()
        s.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        do { let ok = s.moveAppProfileBinding(from: Gesture(.down, .up), to: Gesture(.up, .down, .up), bundleIdentifier: "com.apple.Safari"); #expect(ok) }
        #expect(s.appProfileReference(for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari") == nil)
        #expect(s.appProfileReference(for: Gesture(.up, .down, .up), bundleIdentifier: "com.apple.Safari") == .builtIn(.undo))
    }

    @Test("moving refuses occupied, empty, equal, unbound and unknown-shortcut cases")
    func moveRefusals() {
        var s = settingsWithSafari()
        s.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        s.setAppProfileBinding(.builtIn(.redo), for: Gesture(.up, .left), bundleIdentifier: "com.apple.Safari")
        s.setAppProfileBinding(.builtIn(.undo), for: Gesture(.left, .down), bundleIdentifier: "com.apple.Safari")
        let before = s
        do { let ok = s.moveAppProfileBinding(from: Gesture(.down, .up), to: Gesture(.up, .left), bundleIdentifier: "com.apple.Safari") == false; #expect(ok) }
        do { let ok = s.moveAppProfileBinding(from: Gesture(.down, .up), to: Gesture(.left, .down), bundleIdentifier: "com.apple.Safari") == false; #expect(ok) }
        do { let ok = s.moveAppProfileBinding(from: Gesture(.down, .up), to: Gesture([]), bundleIdentifier: "com.apple.Safari") == false; #expect(ok) }
        do { let ok = s.moveAppProfileBinding(from: Gesture(.down, .up), to: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari") == false; #expect(ok) }
        do { let ok = s.moveAppProfileBinding(from: Gesture(.right, .up), to: Gesture(.up, .right), bundleIdentifier: "com.apple.Safari") == false; #expect(ok) }
        #expect(s == before)
    }

    @Test("moving onto a gesture that is only bound globally works")
    func moveOntoGlobalOnly() {
        var s = settingsWithSafari()
        s.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        do { let ok = s.moveAppProfileBinding(from: Gesture(.down, .up), to: Gesture(.left), bundleIdentifier: "com.apple.Safari"); #expect(ok) }
        #expect(s.appProfileReference(for: Gesture(.left), bundleIdentifier: "com.apple.Safari") == .builtIn(.undo))
    }

    @Test("profile bindings drop unknown shortcuts and ignore removed entries")
    func effectiveBindingsFilter() {
        let s = GestoSettings(appProfiles: [
            StoredAppProfile(bundleIdentifier: "com.a", name: "A", bindingOverrides: [
                Gesture(.up): .bound(.userShortcut(id: "gone")),
                Gesture(.down): .removed,
                Gesture(.left): .bound(.builtIn(.back)),
            ])!,
        ])
        #expect(s.appProfileBindings(bundleIdentifier: "com.a") == ActionBindings([Gesture(.left): .builtIn(.back)]))
    }

    @Test("binding entries follow hint order")
    func entriesInHintOrder() {
        let s = GestoSettings(appProfiles: [
            StoredAppProfile(bundleIdentifier: "com.a", name: "A", bindingOverrides: [
                Gesture(.left): .bound(.builtIn(.back)),
                Gesture(.down): .bound(.builtIn(.undo)),
            ])!,
        ])
        let gestures = s.appProfileBindingEntries(bundleIdentifier: "com.a").map(\.gesture)
        #expect(gestures == [Gesture(.left), Gesture(.down)].sorted { Gesture.precedesInHints($0, $1) })
        #expect(s.appProfileBindingEntries(bundleIdentifier: "com.unknown").isEmpty)
    }

    @Test("gestures of a reference are filtered and ordered")
    func gesturesForReference() {
        var s = settingsWithSafari()
        s.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        s.setAppProfileBinding(.builtIn(.undo), for: Gesture(.up, .left), bundleIdentifier: "com.apple.Safari")
        s.setAppProfileBinding(.builtIn(.redo), for: Gesture(.right), bundleIdentifier: "com.apple.Safari")
        #expect(s.appProfileGestures(for: .builtIn(.undo), bundleIdentifier: "com.apple.Safari").count == 2)
        #expect(s.appProfileGestures(for: .builtIn(.redo), bundleIdentifier: "com.apple.Safari") == [Gesture(.right)])
    }

    @Test("catalog input keeps stored order and uses the settings source")
    func actionProfilesInOrder() {
        var s = settingsWithSafari()
        s.addAppProfile(LauncherApp(bundleIdentifier: "com.apple.Mail", name: "Mail")!, reservedBundleIdentifiers: reserved)
        s.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Mail")
        let profiles = s.appProfileActionProfiles()
        #expect(profiles.map(\.bundleIdentifier) == ["com.apple.Safari", "com.apple.Mail"])
        #expect(profiles.allSatisfy { $0.source == StoredAppProfile.source })
        #expect(profiles[1].bindings == ActionBindings([Gesture(.down, .up): .builtIn(.undo)]))
    }

    @Test("profile mutations leave global overrides, shortcuts, switches and other profiles alone")
    func otherStateUnchanged() {
        var s = settingsWithSafari()
        s.setGlobalBinding(.builtIn(.back), for: Gesture(.right, .down), defaults: ActionMap.globalDefaults)
        s.disabledActions = [.undo]
        s.userShortcuts = [shortcut("reload")]
        let globalBefore = s.globalBindingOverrides
        let shortcutsBefore = s.userShortcuts
        let disabledBefore = s.disabledActions
        s.addAppProfile(LauncherApp(bundleIdentifier: "com.apple.Mail", name: "Mail")!, reservedBundleIdentifiers: reserved)
        s.setAppProfileBinding(.userShortcut(id: "reload"), for: Gesture(.down), bundleIdentifier: "com.apple.Safari")
        s.moveAppProfileBinding(from: Gesture(.down), to: Gesture(.up), bundleIdentifier: "com.apple.Safari")
        s.renameAppProfile(bundleIdentifier: "com.apple.Mail", to: "Post")
        s.removeAppProfile(bundleIdentifier: "com.apple.Mail")
        #expect(s.globalBindingOverrides == globalBefore)
        #expect(s.userShortcuts == shortcutsBefore)
        #expect(s.disabledActions == disabledBefore)
        #expect(s.appProfile(forBundleIdentifier: "com.apple.Safari")?.bindingOverrides == [Gesture(.up): .bound(.userShortcut(id: "reload"))])
    }

    @Test("setAppProfileBinding rejects profileShortcut")
    func rejectsProfileShortcut() {
        var s = settingsWithSafari()
        let ok = s.setAppProfileBinding(.profileShortcut(title: "Reload"), for: Gesture(.down), bundleIdentifier: "com.apple.Safari")
        #expect(!ok)
        #expect(s.appProfile(forBundleIdentifier: "com.apple.Safari")?.bindingOverrides.isEmpty == true)
    }
}

@Suite("Dangling profile shortcuts")
struct DanglingProfileShortcutTests {
    @Test("an unresolvable shortcut blocks the global gesture in that app")
    func danglingBlocksGlobal() {
        let s = GestoSettings(
            globalBindingOverrides: [:],
            appProfiles: [
                StoredAppProfile(bundleIdentifier: "com.apple.Safari", name: "Safari", bindingOverrides: [
                    Gesture(.left): .bound(.userShortcut(id: "gone")),
                ])!,
            ]
        )
        let catalog = ProfileCatalog(
            global: ActionBindings(.globalDefaults),
            bundled: [],
            user: s.appProfileActionProfiles()
        )
        #expect(catalog.bindings(forBundleIdentifier: "com.apple.Safari").action(for: Gesture(.left)) == nil)
        #expect(catalog.bindings(forBundleIdentifier: "com.apple.Mail").action(for: Gesture(.left)) == .builtIn(.back))
    }
}
