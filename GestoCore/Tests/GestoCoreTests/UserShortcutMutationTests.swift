import Foundation
import Testing
@testable import GestoCore

@MainActor
private final class InMemorySettingsStorage: SettingsStorage {
    var data: Data?

    init(data: Data? = nil) {
        self.data = data
    }

    func loadSettingsData() -> Data? {
        data
    }

    func saveSettingsData(_ data: Data) {
        self.data = data
    }
}

@Suite("User shortcut mutations")
struct UserShortcutMutationTests {
    private let keysR = KeyCombination(key: "r", modifiers: [.command, .shift])!
    private let keysK = KeyCombination(key: "k", modifiers: [.control])!

    private func vsCode() -> BundledProfileBase {
        BundledProfileBase(ActionProfile(
            bundleIdentifier: "com.microsoft.VSCode",
            source: "com.microsoft.VSCode.json",
            bindings: ActionBindings([Gesture(.up, .left): .builtIn(.undo)])
        ))
    }

    private func app(_ id: String) -> LauncherApp {
        LauncherApp(bundleIdentifier: id, name: "App")!
    }

    @Test("normalizedTitle trims whitespace/newlines and truncates to maximumTitleLength")
    func normalizedTitleTrimsAndTruncates() {
        #expect(UserShortcut.normalizedTitle("  Neu laden  ") == "Neu laden")
        let longTitle = String(repeating: "a", count: 50)
        let normalized = UserShortcut.normalizedTitle(longTitle)
        #expect(normalized == String(repeating: "a", count: 40))
        #expect(normalized?.count == UserShortcut.maximumTitleLength)
    }

    @Test("normalizedTitle rejects empty, whitespace-only and strings with control characters")
    func normalizedTitleRejectsEmptyAndControlCharacters() {
        #expect(UserShortcut.normalizedTitle("") == nil)
        #expect(UserShortcut.normalizedTitle("   ") == nil)
        #expect(UserShortcut.normalizedTitle("A\u{0007}B") == nil)
    }

    @Test("addAppendsAndReturnsShortcut appends shortcut and returns it")
    func addAppendsAndReturnsShortcut() {
        var settings = GestoSettings()
        let shortcut = settings.addUserShortcut(title: "Neu laden", keys: keysR, id: "s1")
        #expect(shortcut != nil)
        #expect(settings.userShortcuts.map(\.id) == ["s1"])
        #expect(shortcut?.title == "Neu laden")
        #expect(shortcut?.keys == keysR)
        #expect(settings.userShortcuts.first?.title == "Neu laden")
        #expect(settings.userShortcuts.first?.keys == keysR)
    }

    @Test("addRejectsEmptyTitle rejects empty or whitespace title")
    func addRejectsEmptyTitle() {
        var settings = GestoSettings()
        let result = settings.addUserShortcut(title: "  ", keys: keysR, id: "s1")
        #expect(result == nil)
        #expect(settings.userShortcuts.isEmpty)
    }

    @Test("addRejectsDuplicateID rejects an id that is already in use")
    func addRejectsDuplicateID() {
        var settings = GestoSettings()
        let first = settings.addUserShortcut(title: "Erstes", keys: keysR, id: "s1")
        #expect(first != nil)
        let duplicate = settings.addUserShortcut(title: "Zweites", keys: keysK, id: "s1")
        #expect(duplicate == nil)
        #expect(settings.userShortcuts.count == 1)
        #expect(settings.userShortcuts.first?.title == "Erstes")
    }

    @Test("addAllowsDuplicateNamesAndKeys allows duplicate names and keys with different ids")
    func addAllowsDuplicateNamesAndKeys() {
        var settings = GestoSettings()
        let first = settings.addUserShortcut(title: "Gleich", keys: keysR, id: "s1")
        let second = settings.addUserShortcut(title: "Gleich", keys: keysR, id: "s2")
        #expect(first != nil)
        #expect(second != nil)
        #expect(settings.userShortcuts.count == 2)
        #expect(settings.userShortcuts.map(\.id) == ["s1", "s2"])
    }

    @Test("addGeneratesIDByDefault creates a non-empty UUID if id is omitted")
    func addGeneratesIDByDefault() {
        var settings = GestoSettings()
        let shortcut = settings.addUserShortcut(title: "Auto ID", keys: keysR)
        #expect(shortcut != nil)
        #expect(!shortcut!.id.isEmpty)
        #expect(settings.userShortcuts.map(\.id) == [shortcut!.id])
    }

    @Test("renameKeepsIDAndKeys renames shortcut and keeps id and keys")
    func renameKeepsIDAndKeys() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Alt", keys: keysR, id: "s1")
        let success = settings.renameUserShortcut(id: "s1", to: "Neu")
        #expect(success == true)
        #expect(settings.userShortcuts.count == 1)
        #expect(settings.userShortcuts.first?.id == "s1")
        #expect(settings.userShortcuts.first?.title == "Neu")
        #expect(settings.userShortcuts.first?.keys == keysR)
    }

    @Test("renameRejectsEmptyTitleAndUnknownID returns false and leaves shortcuts unchanged")
    func renameRejectsEmptyTitleAndUnknownID() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Bleibt", keys: keysR, id: "s1")
        let copy = settings

        #expect(settings.renameUserShortcut(id: "s1", to: "   ") == false)
        #expect(settings == copy)

        #expect(settings.renameUserShortcut(id: "unknown", to: "Anderer Titel") == false)
        #expect(settings == copy)
    }

    @Test("setKeysKeepsIDAndTitle replaces keys while keeping id and title")
    func setKeysKeepsIDAndTitle() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Titel", keys: keysR, id: "s1")
        let success = settings.setUserShortcutKeys(keysK, forID: "s1")
        #expect(success == true)
        #expect(settings.userShortcuts.count == 1)
        #expect(settings.userShortcuts.first?.id == "s1")
        #expect(settings.userShortcuts.first?.title == "Titel")
        #expect(settings.userShortcuts.first?.keys == keysK)
    }

    @Test("setKeysUnknownIDReturnsFalse returns false for unknown id")
    func setKeysUnknownIDReturnsFalse() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Titel", keys: keysR, id: "s1")
        let copy = settings
        #expect(settings.setUserShortcutKeys(keysK, forID: "unknown") == false)
        #expect(settings == copy)
    }

    @Test("usageCountCountsGlobalUserAndBundledDiffs counts global, user and bundled overrides")
    func usageCountCountsGlobalUserAndBundledDiffs() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Kürzel 1", keys: keysR, id: "s1")
        settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)
        settings.addAppProfile(app("com.example.app"), reservedBundleIdentifiers: [])
        settings.setAppProfileBinding(.userShortcut(id: "s1"), for: Gesture(.down), bundleIdentifier: "com.example.app")
        settings.setBundledProfileBinding(.userShortcut(id: "s1"), for: Gesture(.up, .left), base: vsCode())

        #expect(settings.userShortcutUsageCount(id: "s1") == 3)
        #expect(settings.userShortcutUsageCount(id: "other") == 0)
    }

    @Test("removeUnboundShortcut removes an unbound shortcut")
    func removeUnboundShortcut() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Unbound", keys: keysR, id: "s1")
        #expect(settings.removeUserShortcut(id: "s1") == true)
        #expect(settings.userShortcuts.isEmpty)
    }

    @Test("removeRestoresGlobalDefault restores default action when global override is removed")
    func removeRestoresGlobalDefault() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Kürzel 1", keys: keysR, id: "s1")
        settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)

        let success = settings.removeUserShortcut(id: "s1")
        #expect(success == true)
        #expect(settings.globalBindingOverrides[Gesture(.left)] == nil)
        #expect(settings.globalBindings(defaults: .globalDefaults).action(for: Gesture(.left)) == .builtIn(.back))
    }

    @Test("removeDropsAddedGlobalGesture removes added global gesture completely")
    func removeDropsAddedGlobalGesture() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Kürzel 1", keys: keysR, id: "s1")
        let addedGesture = Gesture(.right, .down, .right)
        settings.setGlobalBinding(.userShortcut(id: "s1"), for: addedGesture, defaults: .globalDefaults)

        let success = settings.removeUserShortcut(id: "s1")
        #expect(success == true)
        #expect(settings.globalBindingOverrides[addedGesture] == nil)
        #expect(settings.globalBindings(defaults: .globalDefaults).action(for: addedGesture) == nil)
    }

    @Test("removeClearsUserProfileBindingButKeepsEmptyProfile clears override but leaves profile")
    func removeClearsUserProfileBindingButKeepsEmptyProfile() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Kürzel 1", keys: keysR, id: "s1")
        settings.addAppProfile(app("com.example.app"), reservedBundleIdentifiers: [])
        settings.setAppProfileBinding(.userShortcut(id: "s1"), for: Gesture(.down), bundleIdentifier: "com.example.app")

        let success = settings.removeUserShortcut(id: "s1")
        #expect(success == true)
        #expect(settings.appProfiles.contains(where: { $0.bundleIdentifier == "com.example.app" }))
        #expect(settings.appProfile(forBundleIdentifier: "com.example.app")?.bindingOverrides.isEmpty == true)
    }

    @Test("removeDropsEmptyEnabledBundledEntry drops enabled bundled diff that becomes empty")
    func removeDropsEmptyEnabledBundledEntry() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Kürzel 1", keys: keysR, id: "s1")
        settings.setBundledProfileBinding(.userShortcut(id: "s1"), for: Gesture(.up, .left), base: vsCode())
        #expect(settings.bundledProfileHasChanges(vsCode()) == true)

        let success = settings.removeUserShortcut(id: "s1", bundledBundleIdentifiers: ["com.microsoft.VSCode"])
        #expect(success == true)
        #expect(settings.bundledProfileHasChanges(vsCode()) == false)
    }

    @Test("removeKeepsDisabledBundledEntry keeps bundled diff when switched off even if overrides are empty")
    func removeKeepsDisabledBundledEntry() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Kürzel 1", keys: keysR, id: "s1")
        settings.setBundledProfileBinding(.userShortcut(id: "s1"), for: Gesture(.up, .left), base: vsCode())
        settings.setBundledProfileEnabled(false, base: vsCode())

        let success = settings.removeUserShortcut(id: "s1", bundledBundleIdentifiers: ["com.microsoft.VSCode"])
        #expect(success == true)
        #expect(settings.bundledProfileHasChanges(vsCode()) == true)
        #expect(settings.isBundledProfileEnabled(vsCode()) == false)
        #expect(settings.appProfile(forBundleIdentifier: vsCode().bundleIdentifier)?.bindingOverrides.isEmpty == true)
    }

    @Test("removeKeepsBundledEntryWithOtherChanges keeps bundled diff if other overrides exist")
    func removeKeepsBundledEntryWithOtherChanges() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Kürzel 1", keys: keysR, id: "s1")
        settings.setBundledProfileBinding(.userShortcut(id: "s1"), for: Gesture(.up, .left), base: vsCode())
        settings.setBundledProfileBinding(.builtIn(.redo), for: Gesture(.down, .up), base: vsCode())

        let success = settings.removeUserShortcut(id: "s1", bundledBundleIdentifiers: ["com.microsoft.VSCode"])
        #expect(success == true)
        #expect(settings.bundledProfileHasChanges(vsCode()) == true)
        #expect(settings.bundledProfileReference(for: Gesture(.down, .up), base: vsCode()) == .builtIn(.redo))
        #expect(settings.bundledProfileReference(for: Gesture(.up, .left), base: vsCode()) == .builtIn(.undo))
    }

    @Test("removeLeavesOtherShortcutsAndBindingsUntouched leaves unaffected shortcuts and bindings intact")
    func removeLeavesOtherShortcutsAndBindingsUntouched() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Kürzel 1", keys: keysR, id: "s1")
        settings.addUserShortcut(title: "Kürzel 2", keys: keysK, id: "s2")
        settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)
        settings.setGlobalBinding(.userShortcut(id: "s2"), for: Gesture(.right, .down), defaults: .globalDefaults)

        let success = settings.removeUserShortcut(id: "s1")
        #expect(success == true)
        #expect(settings.userShortcuts.map(\.id) == ["s2"])
        #expect(settings.globalReference(for: Gesture(.right, .down), defaults: .globalDefaults) == .userShortcut(id: "s2"))
    }

    @Test("removeUnknownIDReturnsFalse returns false and changes nothing for unknown id")
    func removeUnknownIDReturnsFalse() {
        var settings = GestoSettings()
        settings.addUserShortcut(title: "Test", keys: keysR, id: "s1")
        let copy = settings

        let success = settings.removeUserShortcut(id: "unknown")
        #expect(success == false)
        #expect(settings == copy)
    }

    @Test("mutationsSurviveEncodeDecodeRoundTrip roundtrips mutations through SettingsStore")
    @MainActor
    func mutationsSurviveEncodeDecodeRoundTrip() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        store.update { s in
            s.addUserShortcut(title: "Initial", keys: keysR, id: "s1")
            s.addUserShortcut(title: "Second", keys: keysK, id: "s2")
            s.renameUserShortcut(id: "s1", to: "Renamed")
            s.setUserShortcutKeys(keysK, forID: "s1")
        }

        let newStore = SettingsStore(storage: storage)
        #expect(newStore.settings.userShortcuts == store.settings.userShortcuts)
    }
}
