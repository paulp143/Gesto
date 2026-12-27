import Foundation
import Testing
@testable import GestoCore

@Suite("Bundled profile updates")
struct BundledProfileUpdateTests {
    private func vsCodeLike(
        reloadKeys: KeyCombination = KeyCombination(key: "r", modifiers: [.control, .option, .command])!,
        bindings: [Gesture: BoundAction]? = nil
    ) -> ActionProfile {
        let b = bindings.map { ActionBindings($0) } ?? ActionBindings([
            Gesture(.down, .up): .custom(CustomAction(title: "Reload Window", keys: reloadKeys)),
            Gesture(.left, .right): .custom(CustomAction(title: "Close Tab", keys: KeyCombination(key: "w", modifiers: [.command])!)),
            Gesture(.left): .custom(CustomAction(title: "Go Back", keys: KeyCombination(key: "-", modifiers: [.control])!)),
            Gesture(.up, .left): .builtIn(.undo),
        ])
        return ActionProfile(
            bundleIdentifier: "com.microsoft.VSCode",
            source: "com.microsoft.VSCode.json",
            bindings: b
        )
    }

    @Test("v2 changes keys of shortcut: moved user gesture adopts the new keys")
    func v2ChangesKeysOfShortcut() {
        var s = GestoSettings()
        let base1 = BundledProfileBase(vsCodeLike())
        let gSource = Gesture(.down, .up)
        let gTarget = Gesture(.up, .down, .up)

        s.moveBundledProfileBinding(from: gSource, to: gTarget, base: base1)

        let newKeys = KeyCombination(key: "r", modifiers: [.command])!
        let base2 = BundledProfileBase(vsCodeLike(reloadKeys: newKeys))

        let action = s.bundledProfileBindings(base2).action(for: gTarget)
        #expect(action == .custom(CustomAction(title: "Reload Window", keys: newKeys)))
    }

    @Test("v2 changes default at user-modified gesture: user choice remains with new default caption")
    func v2ChangesDefaultAtUserModifiedGesture() {
        var s = GestoSettings()
        let base1 = BundledProfileBase(vsCodeLike())
        let gDownUp = Gesture(.down, .up)

        s.setBundledProfileBinding(.builtIn(.redo), for: gDownUp, base: base1)

        let splitKeys = KeyCombination(key: "\\", modifiers: [.command])!
        let base2 = BundledProfileBase(vsCodeLike(bindings: [
            gDownUp: .custom(CustomAction(title: "Split Editor", keys: splitKeys)),
            Gesture(.left, .right): .custom(CustomAction(title: "Close Tab", keys: KeyCombination(key: "w", modifiers: [.command])!)),
        ]))

        let entry = s.bundledProfileEntries(base2).first { $0.gesture == gDownUp }
        #expect(entry?.origin == .changed(default: .profileShortcut(title: "Split Editor")))
        #expect(entry?.reference == .builtIn(.redo))
        #expect(s.bundledProfileBindings(base2).action(for: gDownUp) == .builtIn(.redo))
    }

    @Test("v2 changes default at user-removed gesture: remains removed with new default")
    func v2ChangesDefaultAtUserRemovedGesture() {
        var s = GestoSettings()
        let base1 = BundledProfileBase(vsCodeLike())
        let gDownUp = Gesture(.down, .up)

        s.setBundledProfileBinding(nil, for: gDownUp, base: base1)

        let splitKeys = KeyCombination(key: "\\", modifiers: [.command])!
        let base2 = BundledProfileBase(vsCodeLike(bindings: [
            gDownUp: .custom(CustomAction(title: "Split Editor", keys: splitKeys)),
            Gesture(.left, .right): .custom(CustomAction(title: "Close Tab", keys: KeyCombination(key: "w", modifiers: [.command])!)),
        ]))

        let entry = s.bundledProfileEntries(base2).first { $0.gesture == gDownUp }
        #expect(entry?.origin == .removed(default: .profileShortcut(title: "Split Editor")))
        #expect(entry?.reference == nil)
        #expect(s.bundledProfileBindings(base2).action(for: gDownUp) == nil)
    }

    @Test("v2 drops gesture that user had modified: entry becomes .added")
    func v2DropsGestureUserModified() {
        var s = GestoSettings()
        let base1 = BundledProfileBase(vsCodeLike())
        let gDownUp = Gesture(.down, .up)

        s.setBundledProfileBinding(.builtIn(.redo), for: gDownUp, base: base1)

        // base2 does not have gDownUp
        let base2 = BundledProfileBase(vsCodeLike(bindings: [
            Gesture(.left, .right): .custom(CustomAction(title: "Close Tab", keys: KeyCombination(key: "w", modifiers: [.command])!)),
        ]))

        let entry = s.bundledProfileEntries(base2).first { $0.gesture == gDownUp }
        #expect(entry?.origin == .added)
        #expect(entry?.reference == .builtIn(.redo))
    }

    @Test("v2 drops gesture that user had removed: tombstone is invisible and cleaned on next write")
    func v2DropsGestureUserRemovedCleansTombstone() {
        var s = GestoSettings()
        let base1 = BundledProfileBase(vsCodeLike())
        let gDownUp = Gesture(.down, .up)

        s.setBundledProfileBinding(nil, for: gDownUp, base: base1)
        #expect(s.appProfiles.first?.bindingOverrides[gDownUp] == .removed)

        let base2 = BundledProfileBase(vsCodeLike(bindings: [
            Gesture(.left, .right): .custom(CustomAction(title: "Close Tab", keys: KeyCombination(key: "w", modifiers: [.command])!)),
        ]))

        // Invisible in entries and bindings
        #expect(s.bundledProfileEntries(base2).first { $0.gesture == gDownUp } == nil)
        #expect(s.bundledProfileBindings(base2).action(for: gDownUp) == nil)

        // Writing another binding against base2 cleans up the obsolete tombstone
        s.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.left, .right), base: base2)
        #expect(s.appProfiles.first?.bindingOverrides[gDownUp] == nil)
    }

    @Test("v2 introduces new default gesture: appears as standard")
    func v2IntroducesNewDefaultGesture() {
        let s = GestoSettings()
        let gNew = Gesture(.up, .down)
        let base2 = BundledProfileBase(vsCodeLike(bindings: [
            gNew: .custom(CustomAction(title: "Zen Mode", keys: KeyCombination(key: "z", modifiers: [.command])!)),
        ]))

        let entry = s.bundledProfileEntries(base2).first { $0.gesture == gNew }
        #expect(entry?.origin == .standard)
        #expect(entry?.reference == .profileShortcut(title: "Zen Mode"))
    }

    @Test("v2 introduces new default gesture on a gesture the user already uses: user wins")
    func v2IntroducesNewDefaultOnUserGesture() {
        var s = GestoSettings()
        let base1 = BundledProfileBase(vsCodeLike())
        let gNew = Gesture(.up, .down)

        s.setBundledProfileBinding(.builtIn(.closeWindow), for: gNew, base: base1)

        let base2 = BundledProfileBase(vsCodeLike(bindings: [
            gNew: .custom(CustomAction(title: "Zen Mode", keys: KeyCombination(key: "z", modifiers: [.command])!)),
        ]))

        let entry = s.bundledProfileEntries(base2).first { $0.gesture == gNew }
        #expect(entry?.origin == .changed(default: .profileShortcut(title: "Zen Mode")))
        #expect(entry?.reference == .builtIn(.closeWindow))
        #expect(s.bundledProfileBindings(base2).action(for: gNew) == .builtIn(.closeWindow))
    }

    @Test("v2 renames title: old reference omitted from bindings until reset brings standard")
    func v2RenamesTitle() {
        var s = GestoSettings()
        let base1 = BundledProfileBase(vsCodeLike())
        let gTarget = Gesture(.up, .down, .up)

        s.setBundledProfileBinding(.profileShortcut(title: "Reload Window"), for: gTarget, base: base1)

        // base2 renamed "Reload Window" to "Restart Window"
        let base2 = BundledProfileBase(vsCodeLike(bindings: [
            Gesture(.down, .up): .custom(CustomAction(title: "Restart Window", keys: KeyCombination(key: "r", modifiers: [.command])!)),
        ]))

        #expect(s.boundAction(for: .profileShortcut(title: "Reload Window"), base: base2) == nil)
        #expect(s.bundledProfileBindings(base2).action(for: gTarget) == nil)

        // Entry remains in bundledProfileEntries so UI surfaces .missingShortcut, and catalog blocks global fallback.
        let entry = s.bundledProfileEntries(base2).first { $0.gesture == gTarget }
        #expect(entry?.origin == .added)
        #expect(entry?.reference == .profileShortcut(title: "Reload Window"))
        let global = ActionBindings([gTarget: .builtIn(.back)])
        let catalog = s.profileCatalog(global: global, bundled: [base2], browserTemplate: .macOS)
        #expect(catalog.bindings(forBundleIdentifier: "com.microsoft.VSCode").action(for: gTarget) == nil)

        s.resetBundledProfileBinding(for: gTarget, base: base2)
        #expect(s.bundledProfileEntries(base2).first { $0.gesture == gTarget } == nil)
    }

    @Test("profileCatalog overlays modified bundled profile on global bindings")
    func catalogOverlaysModifiedBundledProfile() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let gDownUp = Gesture(.down, .up)

        s.setBundledProfileBinding(.builtIn(.undo), for: gDownUp, base: base)

        let global = ActionBindings([Gesture(.left): .builtIn(.back), Gesture(.right): .builtIn(.forward)])
        let catalog = s.profileCatalog(global: global, bundled: [base], browserTemplate: .macOS)

        let vsCodeBindings = catalog.bindings(forBundleIdentifier: "com.microsoft.VSCode")
        #expect(vsCodeBindings.action(for: gDownUp) == .builtIn(.undo))
        #expect(vsCodeBindings.action(for: Gesture(.right)) == .builtIn(.forward))
    }

    @Test("profileCatalog omits switched-off bundled profile so app falls back to globals")
    func catalogOmitsSwitchedOffBundledProfile() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())

        s.setBundledProfileEnabled(false, base: base)

        let global = ActionBindings([Gesture(.left): .builtIn(.back)])
        let catalog = s.profileCatalog(global: global, bundled: [base], browserTemplate: .macOS)

        #expect(catalog.profile(forBundleIdentifier: "com.microsoft.VSCode") == nil)
        #expect(catalog.bindings(forBundleIdentifier: "com.microsoft.VSCode").action(for: Gesture(.left)) == .builtIn(.back))
    }

    @Test("bundled diff never appears in appProfileActionProfiles(excludingBundleIdentifiers:)")
    func diffOmittedFromUserProfiles() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        s.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), base: base)

        let userProfiles = s.appProfileActionProfiles(excludingBundleIdentifiers: ["com.microsoft.VSCode"])
        #expect(userProfiles.isEmpty)
    }

    @Test("user profile is included in catalog and bundled profiles appear first")
    func userProfileIncludedAndOrderPreserved() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        s.addAppProfile(safari, reservedBundleIdentifiers: ["com.microsoft.VSCode"])

        let global = ActionBindings(.globalDefaults)
        let catalog = s.profileCatalog(global: global, bundled: [base], browserTemplate: .macOS)

        #expect(catalog.profiles.map(\.bundleIdentifier) == ["com.microsoft.VSCode", "com.apple.Safari"])
    }

    @Test("stored diff without a matching base is included in catalog as user profile")
    func storedDiffWithoutBaseIncludedAsUserProfile() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        s.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), base: base)

        // If bundled bases does not include VS Code:
        let global = ActionBindings(.globalDefaults)
        let catalog = s.profileCatalog(global: global, bundled: [], browserTemplate: .macOS)

        #expect(catalog.profile(forBundleIdentifier: "com.microsoft.VSCode")?.source == StoredAppProfile.source)
    }
}
