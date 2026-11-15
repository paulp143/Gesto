import Foundation
import Testing
@testable import GestoCore

@Suite("Bundled profile bindings")
struct BundledProfileBindingsTests {
    private func vsCodeLike(
        reloadKeys: KeyCombination = KeyCombination(key: "r", modifiers: [.control, .option, .command])!
    ) -> ActionProfile {
        let bindings = ActionBindings([
            Gesture(.down, .up): .custom(CustomAction(title: "Reload Window", keys: reloadKeys)),
            Gesture(.left, .right): .custom(CustomAction(title: "Close Tab", keys: KeyCombination(key: "w", modifiers: [.command])!)),
            Gesture(.left): .custom(CustomAction(title: "Go Back", keys: KeyCombination(key: "-", modifiers: [.control])!)),
            Gesture(.up, .left): .builtIn(.undo),
        ])
        return ActionProfile(
            bundleIdentifier: "com.microsoft.VSCode",
            source: "com.microsoft.VSCode.json",
            bindings: bindings
        )
    }

    @Test("untouched profile: standard entries, matches bindings, empty appProfiles, enabled, no changes")
    func untouchedProfile() {
        let s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())

        #expect(s.isBundledProfileEnabled(base) == true)
        #expect(s.bundledProfileHasChanges(base) == false)
        #expect(s.appProfiles.isEmpty)

        let entries = s.bundledProfileEntries(base)
        #expect(entries.allSatisfy { $0.origin == .standard })
        #expect(s.bundledProfileBindings(base) == base.profile.bindings)
        #expect(s.bundledActionProfile(base)?.bindings == base.profile.bindings)
    }

    @Test("changing default gesture to undo creates changed entry and stores diff")
    func changeDefaultGesture() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let gDownUp = Gesture(.down, .up)

        let ok = s.setBundledProfileBinding(.builtIn(.undo), for: gDownUp, base: base)
        #expect(ok)
        #expect(s.bundledProfileHasChanges(base) == true)
        #expect(s.appProfiles.count == 1)

        let entry = s.bundledProfileEntries(base).first { $0.gesture == gDownUp }
        #expect(entry?.origin == .changed(default: .profileShortcut(title: "Reload Window")))
        #expect(entry?.reference == .builtIn(.undo))
        #expect(s.bundledProfileBindings(base).action(for: gDownUp) == .builtIn(.undo))
    }

    @Test("reverting changed gesture back to default clears entry and leaves appProfiles empty")
    func revertToDefaultClearsDiff() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let gDownUp = Gesture(.down, .up)

        s.setBundledProfileBinding(.builtIn(.undo), for: gDownUp, base: base)
        #expect(!s.appProfiles.isEmpty)

        s.setBundledProfileBinding(.profileShortcut(title: "Reload Window"), for: gDownUp, base: base)
        #expect(s.appProfiles.isEmpty)
        #expect(s.bundledProfileHasChanges(base) == false)

        let entry = s.bundledProfileEntries(base).first { $0.gesture == gDownUp }
        #expect(entry?.origin == .standard)
    }

    @Test("binding nil to default creates .removed; reset restores standard and removes entry")
    func removeAndResetDefault() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let gDownUp = Gesture(.down, .up)

        s.setBundledProfileBinding(nil, for: gDownUp, base: base)
        #expect(s.bundledProfileReference(for: gDownUp, base: base) == nil)
        #expect(s.bundledProfileBindings(base).action(for: gDownUp) == nil)

        let entry = s.bundledProfileEntries(base).first { $0.gesture == gDownUp }
        #expect(entry?.origin == .removed(default: .profileShortcut(title: "Reload Window")))
        #expect(entry?.reference == nil)

        s.resetBundledProfileBinding(for: gDownUp, base: base)
        #expect(s.appProfiles.isEmpty)
        #expect(s.bundledProfileReference(for: gDownUp, base: base) == .profileShortcut(title: "Reload Window"))
    }

    @Test("binding free gesture creates .added; removing it clears entry without tombstone")
    func addAndRemoveFreeGesture() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let gDownUpRight = Gesture(.down, .up, .right)

        s.setBundledProfileBinding(.builtIn(.undo), for: gDownUpRight, base: base)
        let addedEntry = s.bundledProfileEntries(base).first { $0.gesture == gDownUpRight }
        #expect(addedEntry?.origin == .added)
        #expect(addedEntry?.reference == .builtIn(.undo))

        s.setBundledProfileBinding(nil, for: gDownUpRight, base: base)
        #expect(s.appProfiles.isEmpty)
        #expect(s.bundledProfileEntries(base).first { $0.gesture == gDownUpRight } == nil)
    }

    @Test("binding free gesture to profile shortcut shares CustomAction")
    func bindFreeGestureToProfileShortcut() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let gDownUpRight = Gesture(.down, .up, .right)

        let ok = s.setBundledProfileBinding(.profileShortcut(title: "Reload Window"), for: gDownUpRight, base: base)
        #expect(ok)
        let action = s.bundledProfileBindings(base).action(for: gDownUpRight)
        #expect(action == .custom(CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!)))
    }

    @Test("rejected bindings leave settings completely unchanged")
    func rejectedBindingsLeaveUnchanged() {
        var s = GestoSettings()
        let before = s
        let base = BundledProfileBase(vsCodeLike())

        let ok1 = s.setBundledProfileBinding(.profileShortcut(title: "Unknown"), for: Gesture(.down), base: base)
        #expect(!ok1)
        #expect(s == before)

        let ok2 = s.setBundledProfileBinding(.userShortcut(id: "missing"), for: Gesture(.down), base: base)
        #expect(!ok2)
        #expect(s == before)

        let ok3 = s.setBundledProfileBinding(.builtIn(.undo), for: Gesture([]), base: base)
        #expect(!ok3)
        #expect(s == before)
    }

    @Test("moving binding: source removed, target bound, effective keys identical")
    func moveBinding() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let gSource = Gesture(.down, .up)
        let gTarget = Gesture(.up, .down, .up)

        let ok = s.moveBundledProfileBinding(from: gSource, to: gTarget, base: base)
        #expect(ok)
        #expect(s.bundledProfileReference(for: gSource, base: base) == nil)
        #expect(s.bundledProfileReference(for: gTarget, base: base) == .profileShortcut(title: "Reload Window"))
        #expect(s.bundledProfileBindings(base).action(for: gTarget) == base.profile.bindings.action(for: gSource))
    }

    @Test("moving to bound profile target, empty target, same target, or unbound source is rejected")
    func moveRejectedCases() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let before = s

        // Target already bound with different action
        let ok1 = s.moveBundledProfileBinding(from: Gesture(.down, .up), to: Gesture(.left), base: base)
        #expect(!ok1)
        #expect(s == before)

        // Target already bound with same action (after adding target with same action)
        s.setBundledProfileBinding(.profileShortcut(title: "Reload Window"), for: Gesture(.up, .down, .up), base: base)
        let stateWithDuplicate = s
        let ok2 = s.moveBundledProfileBinding(from: Gesture(.down, .up), to: Gesture(.up, .down, .up), base: base)
        #expect(!ok2)
        #expect(s == stateWithDuplicate)

        // Empty target
        let ok3 = s.moveBundledProfileBinding(from: Gesture(.down, .up), to: Gesture([]), base: base)
        #expect(!ok3)

        // Target == source
        let ok4 = s.moveBundledProfileBinding(from: Gesture(.down, .up), to: Gesture(.down, .up), base: base)
        #expect(!ok4)

        // Unbound source
        let ok5 = s.moveBundledProfileBinding(from: Gesture(.right), to: Gesture(.up, .down, .up), base: base)
        #expect(!ok5)
    }

    @Test("moving to gesture only bound globally succeeds")
    func moveToGloballyBoundGestureSucceeds() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        // Global forward gesture is Gesture(.right), which is not in vsCodeLike
        let gRight = Gesture(.right)
        #expect(base.references[gRight] == nil)

        let ok = s.moveBundledProfileBinding(from: Gesture(.down, .up), to: gRight, base: base)
        #expect(ok)
        #expect(s.bundledProfileReference(for: gRight, base: base) == .profileShortcut(title: "Reload Window"))
    }

    @Test("moving back to original gesture clears diff completely")
    func moveAndMoveBackClearsDiff() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let gSource = Gesture(.down, .up)
        let gTarget = Gesture(.up, .down, .up)

        s.moveBundledProfileBinding(from: gSource, to: gTarget, base: base)
        #expect(!s.appProfiles.isEmpty)

        s.moveBundledProfileBinding(from: gTarget, to: gSource, base: base)
        #expect(s.appProfiles.isEmpty)
        #expect(s.bundledProfileHasChanges(base) == false)
    }

    @Test("setBundledProfileEnabled toggles enabled state and removes diff when re-enabled with empty overrides")
    func toggleEnabledState() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())

        s.setBundledProfileEnabled(false, base: base)
        #expect(s.isBundledProfileEnabled(base) == false)
        #expect(s.bundledProfileHasChanges(base) == true)
        #expect(s.bundledActionProfile(base) == nil)
        #expect(s.appProfiles.first?.isEnabled == false)

        // Overrides stay while disabled
        s.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.left), base: base)
        #expect(s.bundledProfileReference(for: Gesture(.left), base: base) == .builtIn(.undo))

        // Reset binding and re-enable: diff becomes empty and is removed
        s.resetBundledProfileBinding(for: Gesture(.left), base: base)
        s.setBundledProfileEnabled(true, base: base)
        #expect(s.appProfiles.isEmpty)
        #expect(s.isBundledProfileEnabled(base) == true)
    }

    @Test("resetBundledProfile clears stored entry completely")
    func factoryResetProfile() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())

        s.setBundledProfileEnabled(false, base: base)
        s.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.left), base: base)
        #expect(!s.appProfiles.isEmpty)

        s.resetBundledProfile(base)
        #expect(s.appProfiles.isEmpty)
        #expect(s.isBundledProfileEnabled(base) == true)
        #expect(s.bundledProfileBindings(base) == base.profile.bindings)
    }

    @Test("bundledProfileEntries follows hint order and gestures lookup works after changes")
    func hintOrderAndGesturesLookup() {
        var s = GestoSettings()
        let base = BundledProfileBase(vsCodeLike())
        let gDownUp = Gesture(.down, .up)
        let gDownUpRight = Gesture(.down, .up, .right)

        s.setBundledProfileBinding(.profileShortcut(title: "Reload Window"), for: gDownUpRight, base: base)

        let entries = s.bundledProfileEntries(base)
        let gestures = entries.map(\.gesture)
        let expectedSorted = gestures.sorted { Gesture.precedesInHints($0, $1) }
        #expect(gestures == expectedSorted)

        let reloadGestures = s.bundledProfileGestures(for: .profileShortcut(title: "Reload Window"), base: base)
        #expect(Set(reloadGestures) == Set([gDownUp, gDownUpRight]))
    }

    @Test("mutations on bundled profiles do not affect global settings or other profiles")
    func isolationFromGlobalSettings() {
        var s = GestoSettings()
        let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        s.addAppProfile(safari, reservedBundleIdentifiers: ["com.microsoft.VSCode"])
        s.setGlobalBinding(.builtIn(.redo), for: Gesture(.up, .left), defaults: .globalDefaults)

        let globalBefore = s.globalBindingOverrides
        let shortcutsBefore = s.userShortcuts
        let disabledBefore = s.disabledActions
        let safariBefore = s.appProfile(forBundleIdentifier: "com.apple.Safari")

        let base = BundledProfileBase(vsCodeLike())
        s.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), base: base)
        s.setBundledProfileEnabled(false, base: base)

        #expect(s.globalBindingOverrides == globalBefore)
        #expect(s.userShortcuts == shortcutsBefore)
        #expect(s.disabledActions == disabledBefore)
        #expect(s.appProfile(forBundleIdentifier: "com.apple.Safari") == safariBefore)
    }
}
