import Foundation
import Testing
@testable import GestoCore

@Suite("Global bindings")
struct GlobalBindingsTests {
    let defaults = ActionMap.globalDefaults

    @Test("Without overrides, globalBindings matches defaults")
    func withoutOverridesMatchesDefaults() {
        let settings = GestoSettings()
        #expect(settings.globalBindings(defaults: defaults) == ActionBindings(defaults))
    }

    @Test(".bound replaces default and adds to new gesture")
    func boundReplacesDefaultAndAddsNew() {
        var settings = GestoSettings()
        let gUpLeft = Gesture(.up, .left)
        let gDownLeft = Gesture(.down, .left)

        settings.setGlobalBinding(.builtIn(.redo), for: gUpLeft, defaults: defaults)
        settings.setGlobalBinding(.builtIn(.undo), for: gDownLeft, defaults: defaults)

        let bindings = settings.globalBindings(defaults: defaults)
        #expect(bindings.action(for: gUpLeft) == .builtIn(.redo))
        #expect(bindings.action(for: gDownLeft) == .builtIn(.undo))
    }

    @Test(".removed deletes down gesture; globalReference is nil")
    func removedDeletesGesture() {
        var settings = GestoSettings()
        let gDown = Gesture(.down)
        settings.setGlobalBinding(nil, for: gDown, defaults: defaults)

        #expect(settings.globalReference(for: gDown, defaults: defaults) == nil)
        #expect(settings.globalBindings(defaults: defaults).action(for: gDown) == nil)
    }

    @Test("Unknown user shortcut id leaves gesture unbound in globalBindings")
    func unknownShortcutLeavesGestureUnbound() {
        var settings = GestoSettings()
        let gUpLeft = Gesture(.up, .left)
        settings.globalBindingOverrides[gUpLeft] = .bound(.userShortcut(id: "nonexistent"))

        #expect(settings.globalBindings(defaults: defaults).action(for: gUpLeft) == nil)
    }

    @Test("userShortcut with known id binds custom action in globalBindings")
    func knownShortcutBindsCustomAction() {
        let keys = KeyCombination(key: "t", modifiers: [.command])!
        let shortcut = UserShortcut(id: "sc-tab", title: "New Tab", keys: keys)!
        var settings = GestoSettings(userShortcuts: [shortcut])
        let gDownLeft = Gesture(.down, .left)
        settings.setGlobalBinding(.userShortcut(id: "sc-tab"), for: gDownLeft, defaults: defaults)

        let bindings = settings.globalBindings(defaults: defaults)
        #expect(bindings.action(for: gDownLeft) == .custom(CustomAction(title: "New Tab", keys: keys, userShortcutID: "sc-tab")))
    }

    @Test("Normalization: setting default gesture back to default removes override; removing added gesture removes entry; removing default sets .removed")
    func normalization() {
        var settings = GestoSettings()
        let gLeft = Gesture(.left) // default is .back
        let gNew = Gesture(.right, .down, .right) // not a default

        // 1. Changing default to something else sets override
        settings.setGlobalBinding(.builtIn(.forward), for: gLeft, defaults: defaults)
        #expect(settings.globalBindingOverrides[gLeft] == .bound(.builtIn(.forward)))

        // 2. Setting it back to its default removes override
        settings.setGlobalBinding(.builtIn(.back), for: gLeft, defaults: defaults)
        #expect(settings.globalBindingOverrides[gLeft] == nil)

        // 3. Adding a new gesture and then removing it deletes entry from overrides
        settings.setGlobalBinding(.builtIn(.redo), for: gNew, defaults: defaults)
        #expect(settings.globalBindingOverrides[gNew] == .bound(.builtIn(.redo)))
        settings.setGlobalBinding(nil, for: gNew, defaults: defaults)
        #expect(settings.globalBindingOverrides[gNew] == nil)

        // 4. Removing a default gesture sets .removed tombstone
        settings.setGlobalBinding(nil, for: gLeft, defaults: defaults)
        #expect(settings.globalBindingOverrides[gLeft] == .removed)
    }

    @Test("Empty gesture and unknown shortcut id cause no changes in setGlobalBinding")
    func emptyGestureAndUnknownShortcutNoOp() {
        var settings = GestoSettings()
        let before = settings

        settings.setGlobalBinding(.builtIn(.redo), for: .empty, defaults: defaults)
        #expect(settings == before)

        settings.setGlobalBinding(.userShortcut(id: "unknown"), for: Gesture(.down, .up), defaults: defaults)
        #expect(settings == before)
    }

    @Test("One action bound to three gestures: all three present, globalGestures sorted")
    func multipleGesturesForOneAction() {
        var settings = GestoSettings()
        let g1 = Gesture(.left) // default .back
        let g2 = Gesture(.down, .left)
        let g3 = Gesture(.up, .down, .left)

        settings.setGlobalBinding(.builtIn(.back), for: g2, defaults: defaults)
        settings.setGlobalBinding(.builtIn(.back), for: g3, defaults: defaults)

        let bindings = settings.globalBindings(defaults: defaults)
        #expect(bindings.action(for: g1) == .builtIn(.back))
        #expect(bindings.action(for: g2) == .builtIn(.back))
        #expect(bindings.action(for: g3) == .builtIn(.back))

        let gestures = settings.globalGestures(for: .builtIn(.back), defaults: defaults)
        #expect(gestures == [g1, g2, g3].sorted(by: Gesture.precedesInHints))
    }

    @Test("globalBindingEntries: all defaults standard without overrides; changed, added, removed cases, hint sorted")
    func globalBindingEntries() {
        let cleanSettings = GestoSettings()
        let entries = cleanSettings.globalBindingEntries(defaults: defaults)
        #expect(entries.count == defaults.allReferences.count)
        #expect(entries.allSatisfy { $0.origin == .standard })

        var customized = GestoSettings()
        let gLeft = Gesture(.left)
        let gDown = Gesture(.down)
        let gAdded = Gesture(.right, .down, .right)

        customized.setGlobalBinding(.builtIn(.redo), for: gLeft, defaults: defaults) // changed
        customized.setGlobalBinding(nil, for: gDown, defaults: defaults) // removed
        customized.setGlobalBinding(.builtIn(.undo), for: gAdded, defaults: defaults) // added

        let customEntries = customized.globalBindingEntries(defaults: defaults)
        let leftEntry = customEntries.first { $0.gesture == gLeft }
        #expect(leftEntry?.origin == .changed(default: .builtIn(.back)))
        #expect(leftEntry?.reference == .builtIn(.redo))

        let downEntry = customEntries.first { $0.gesture == gDown }
        #expect(downEntry?.origin == .removed(default: .builtIn(.openAppMenu)))
        #expect(downEntry?.reference == nil)

        let addedEntry = customEntries.first { $0.gesture == gAdded }
        #expect(addedEntry?.origin == .added)
        #expect(addedEntry?.reference == .builtIn(.undo))

        // Check hint ordering
        for i in 0..<(customEntries.count - 1) {
            #expect(Gesture.precedesInHints(customEntries[i].gesture, customEntries[i + 1].gesture))
        }
    }

    @Test("resetGlobalBinding and resetAllGlobalBindings leave disabledActions and userShortcuts untouched")
    func resetsLeaveDisabledActionsAndShortcuts() {
        let keys = KeyCombination(key: "r", modifiers: [.command])!
        let shortcut = UserShortcut(id: "sc-1", title: "Reload", keys: keys)!
        var settings = GestoSettings(
            disabledActions: [.closeWindow],
            userShortcuts: [shortcut]
        )
        settings.setGlobalBinding(.builtIn(.redo), for: Gesture(.left), defaults: defaults)
        settings.setGlobalBinding(.builtIn(.undo), for: Gesture(.down, .up), defaults: defaults)

        settings.resetGlobalBinding(for: Gesture(.left))
        #expect(settings.globalBindingOverrides[Gesture(.left)] == nil)
        #expect(settings.disabledActions == [.closeWindow])
        #expect(settings.userShortcuts == [shortcut])

        settings.resetAllGlobalBindings()
        #expect(settings.globalBindingOverrides.isEmpty)
        #expect(settings.disabledActions == [.closeWindow])
        #expect(settings.userShortcuts == [shortcut])
    }

    @Test("openAppMenu mapped to left-down resolves opensMenu")
    func openAppMenuMappedToOtherGesture() {
        var settings = GestoSettings()
        let gLeftDown = Gesture(.left, .down)
        settings.setGlobalBinding(.builtIn(.openAppMenu), for: gLeftDown, defaults: defaults)

        let resolver = ActionResolver(bindings: settings.globalBindings(defaults: defaults))
        #expect(resolver.resolve(gLeftDown).opensMenu == true)
    }

    @Test("Legacy JSON with systemFunctionGestures yields .added entry; override wins over it")
    func legacySystemFunctionGesturesTransition() {
        let gUp = Gesture(.up)
        let json = #"{"systemFunctionGestures":{"volumeUp":["up"]}}"#
        var settings = GestoSettings.decoded(from: Data(json.utf8))

        let entries = settings.globalBindingEntries(defaults: defaults)
        let entry = entries.first { $0.gesture == gUp }
        #expect(entry?.origin == .added)
        #expect(entry?.reference == .system(.volumeUp))

        // Override wins over legacy system function gesture
        settings.setGlobalBinding(.builtIn(.redo), for: gUp, defaults: defaults)
        let overriddenEntries = settings.globalBindingEntries(defaults: defaults)
        let overriddenEntry = overriddenEntries.first { $0.gesture == gUp }
        #expect(overriddenEntry?.origin == .added)
        #expect(overriddenEntry?.reference == .builtIn(.redo))
    }

    @Test("boundAction for profileShortcut is always nil globally")
    func profileShortcutBoundActionIsNil() {
        let settings = GestoSettings()
        #expect(settings.boundAction(for: .profileShortcut(title: "Reload Window")) == nil)
    }

    @Test("setGlobalBinding with profileShortcut is ignored and leaves settings unchanged")
    func setGlobalBindingProfileShortcutIgnored() {
        var settings = GestoSettings()
        let before = settings
        let gLeftDown = Gesture(.left, .down)
        settings.setGlobalBinding(.profileShortcut(title: "Reload Window"), for: gLeftDown, defaults: defaults)
        #expect(settings == before)
    }

    @Test("Decode filters out profileShortcut in globalBindingOverrides while keeping other overrides")
    func decodeFiltersProfileShortcutInGlobalOverrides() {
        let json = """
        {
            "globalBindingOverrides": [
                {"gesture": ["up", "left"], "profileShortcut": "Reload Window"},
                {"gesture": ["down", "left"], "action": "undo"}
            ]
        }
        """
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        #expect(settings.globalBindingOverrides[Gesture(.up, .left)] == nil)
        #expect(settings.globalBindingOverrides[Gesture(.down, .left)] == .bound(.builtIn(.undo)))
    }

    @Test("boundAction for activateApp returns activateApp")
    func boundActionForActivateApp() {
        let settings = GestoSettings()
        #expect(settings.boundAction(for: .activateApp(.finder)) == .activateApp(.finder))
    }

    @Test("activatesSameApp ignores name and bundle id case")
    func activatesSameAppIgnoresNameAndCase() throws {
        let upper = try #require(LauncherApp(bundleIdentifier: "COM.APPLE.FINDER", name: "My Finder"))
        let other = try #require(LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari"))
        #expect(ActionReference.activateApp(.finder).activatesSameApp(as: .activateApp(upper)))
        #expect(!ActionReference.activateApp(.finder).activatesSameApp(as: .activateApp(other)))
        #expect(!ActionReference.activateApp(.finder).activatesSameApp(as: .builtIn(.undo)))
        #expect(!ActionReference.activateApp(.finder).activatesSameApp(as: nil))
    }

    @Test("Finder default is standard on left-right-up")
    func finderDefaultIsStandard() {
        let settings = GestoSettings()
        let entry = settings.globalBindingEntries(defaults: defaults).first { $0.gesture == Gesture(.left, .right, .up) }
        #expect(entry == GlobalBindingEntry(
            gesture: Gesture(.left, .right, .up),
            reference: .activateApp(.finder),
            origin: .standard
        ))
    }

    @Test("Binding another app on Finder default gesture produces changed entry")
    func otherAppOnFinderGestureIsChanged() throws {
        var settings = GestoSettings()
        let safari = try #require(LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari"))
        let gesture = Gesture(.left, .right, .up)
        settings.setGlobalBinding(.activateApp(safari), for: gesture, defaults: defaults)

        let entry = settings.globalBindingEntries(defaults: defaults).first { $0.gesture == gesture }
        #expect(entry == GlobalBindingEntry(
            gesture: gesture,
            reference: .activateApp(safari),
            origin: .changed(default: .activateApp(.finder))
        ))
    }

    @Test("Picking Finder with another name on Finder default stores no override")
    func pickingFinderWithOtherNameStoresNoOverride() throws {
        var settings = GestoSettings()
        let renamedFinder = try #require(LauncherApp(bundleIdentifier: "COM.APPLE.FINDER", name: "Finder Renamed"))
        let gesture = Gesture(.left, .right, .up)
        settings.setGlobalBinding(.activateApp(renamedFinder), for: gesture, defaults: defaults)

        #expect(settings.globalBindingOverrides[gesture] == nil)
        let entry = settings.globalBindingEntries(defaults: defaults).first { $0.gesture == gesture }
        #expect(entry?.origin == .standard)
    }

    @Test("activateApp moves and resets cleanly")
    func activateAppMovesAndResets() throws {
        var settings = GestoSettings()
        let safari = try #require(LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari"))
        let source = Gesture(.up)
        let target = Gesture(.left, .down)
        settings.setGlobalBinding(.activateApp(safari), for: source, defaults: defaults)
        let moved = settings.moveGlobalBinding(from: source, to: target, defaults: defaults)
        #expect(moved)
        #expect(settings.globalReference(for: source, defaults: defaults) == nil)
        #expect(settings.globalReference(for: target, defaults: defaults) == .activateApp(safari))

        settings.resetGlobalBinding(for: target)
        #expect(settings.globalReference(for: target, defaults: defaults) == nil)
        #expect(settings.globalBindingOverrides.isEmpty)
    }

    @Test("Legacy openFinder override decodes into activateApp(.finder) and resolves in GestoSettings")
    func legacyOpenFinderMigratesInGestoSettings() throws {
        let json = Data(#"{"globalBindingOverrides":[{"gesture":["up","left","down"],"action":"openFinder"}]}"#.utf8)
        let settings = try JSONDecoder().decode(GestoSettings.self, from: json)
        let gesture = Gesture(.up, .left, .down)
        #expect(settings.globalBindingOverrides[gesture] == .bound(.activateApp(.finder)))
        let entry = settings.globalBindingEntries(defaults: defaults).first { $0.gesture == gesture }
        #expect(entry == GlobalBindingEntry(gesture: gesture, reference: .activateApp(.finder), origin: .added))

        let reencoded = try JSONEncoder().encode(settings)
        let roundtripped = try JSONDecoder().decode(GestoSettings.self, from: reencoded)
        #expect(roundtripped.globalBindingOverrides[gesture] == .bound(.activateApp(.finder)))
    }

    @Test("globalGestures matches activateApp by case-insensitive bundle id")
    func globalGesturesMatchesSameAppCaseInsensitively() throws {
        var settings = GestoSettings()
        let safariUpper = try #require(LauncherApp(bundleIdentifier: "COM.APPLE.SAFARI", name: "Safari Browser"))
        let safariLower = try #require(LauncherApp(bundleIdentifier: "com.apple.safari", name: "Safari"))
        settings.setGlobalBinding(.activateApp(safariUpper), for: Gesture(.up), defaults: defaults)
        #expect(settings.globalGestures(for: .activateApp(safariLower), defaults: defaults) == [Gesture(.up)])
    }
}
