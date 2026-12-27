import Foundation
import GestoCore
import Testing

@MainActor
@Suite("App profiles settings model")
struct AppProfilesSettingsModelTests {
    private struct Fixture {
        let storage: InMemorySettingsStorage
        let settings: SettingsModel
        let source: FakeGestureCaptureSource
        let picker: FakeApplicationPicker
        let model: AppProfilesSettingsModel
    }

    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let reload = CustomAction(title: "Get Info", keys: KeyCombination(key: "i", modifiers: [.command])!)

    private var finderProfile: ActionProfile {
        ActionProfile(
            bundleIdentifier: "com.apple.finder",
            source: "com.apple.finder.json",
            bindings: ActionBindings([Gesture(.down): .custom(reload), Gesture(.left): .builtIn(.back)])
        )
    }

    private var vscodeProfile: ActionProfile {
        ActionProfile(bundleIdentifier: "com.microsoft.VSCode", source: "com.microsoft.VSCode.json", bindings: ActionBindings())
    }

    private func makeFixture(
        bundled: [ActionProfile] = [],
        storageData: Data? = nil,
        picker: FakeApplicationPicker = FakeApplicationPicker(),
        activateAppPicker: any ApplicationPicker = FakeApplicationPicker()
    ) -> Fixture {
        let storage = InMemorySettingsStorage(data: storageData)
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        let model = AppProfilesSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: controller,
            picker: picker,
            bundledProfiles: bundled,
            activateAppPicker: activateAppPicker,
            appName: { $0.lowercased() == "com.apple.finder" ? "Finder" : nil }
        )
        return Fixture(storage: storage, settings: settings, source: source, picker: picker, model: model)
    }

    private func addSafari(_ f: Fixture) {
        f.settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        f.model.select("com.apple.safari")
    }

    @Test("a bundled profile whose app is not installed is hidden")
    func notInstalledHidden() {
        let f = makeFixture(bundled: [finderProfile, vscodeProfile])
        #expect(f.model.profiles.map(\.name) == ["Finder"])
    }

    @Test("bundled profiles are listed with their names, the identifier as fallback")
    func bundledListed() {
        let f = makeFixture(bundled: [finderProfile, vscodeProfile])
        // VS Code is not installed, but switched off: it stays listed, with its identifier as name.
        f.settings.setBundledProfileEnabled(false, base: BundledProfileBase(vscodeProfile))
        #expect(f.model.profiles.allSatisfy { $0.isBundled })
        #expect(Set(f.model.profiles.map(\.name)) == ["Finder", "com.microsoft.VSCode"])
    }

    @Test("the first visible profile is selected at the start")
    func startSelectionIsFirstVisible() {
        let f = makeFixture(bundled: [vscodeProfile, finderProfile])
        #expect(f.model.selectedID == "com.apple.finder")
    }

    @Test("without a visible profile nothing is selected")
    func noVisibleProfileNoSelection() {
        let f = makeFixture(bundled: [vscodeProfile])
        #expect(f.model.profiles.isEmpty)
        #expect(f.model.selectedID == nil)
    }

    @Test("a reset profile of a missing app stays listed until the selection changes")
    func resetStaysListedWhileSelected() {
        let f = makeFixture(bundled: [finderProfile, vscodeProfile])
        let base = BundledProfileBase(vscodeProfile)
        f.settings.setBundledProfileEnabled(false, base: base)
        f.model.select("com.microsoft.vscode")
        f.settings.resetBundledProfile(base)
        #expect(f.model.profiles.map(\.id).contains("com.microsoft.vscode"))
        f.model.select("com.apple.finder")
        #expect(!f.model.profiles.map(\.id).contains("com.microsoft.vscode"))
    }

    @Test("adding a hidden app reveals its profile, selects it and shows the hint")
    func addingHiddenAppReveals() {
        let vscodeApp = LauncherApp(bundleIdentifier: "com.microsoft.VSCode", name: "Visual Studio Code")!
        let picker = FakeApplicationPicker(result: .picked(vscodeApp))
        let f = makeFixture(bundled: [vscodeProfile], picker: picker)
        #expect(f.model.profiles.isEmpty)
        f.model.addProfile()
        #expect(f.model.profiles.map(\.id) == ["com.microsoft.vscode"])
        #expect(f.model.profiles.first?.name == "Visual Studio Code")
        #expect(f.model.selectedID == "com.microsoft.vscode")
        #expect(f.model.infoMessage != nil)
    }

    @Test("a stored entry with a bundled identifier is hidden")
    func storedBundledHidden() throws {
        let json = Data(#"{"appProfiles":[{"bundleIdentifier":"com.apple.finder","name":"Mine"}]}"#.utf8)
        let f = makeFixture(bundled: [finderProfile], storageData: json)
        #expect(f.model.profiles.count == 1)
        #expect(f.model.profiles.first?.isBundled == true)
    }

    @Test("profiles are sorted by name")
    func sortedByName() {
        let f = makeFixture(bundled: [finderProfile])
        f.settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        #expect(f.model.profiles.map(\.name) == ["Finder", "Safari"])
    }

    @Test("adding a picked app creates the profile, selects it and persists it")
    func addCreatesAndSelects() {
        let picker = FakeApplicationPicker(result: .picked(safari))
        let f = makeFixture(picker: picker)
        f.model.addProfile()
        #expect(f.model.selectedProfile?.bundleIdentifier == "com.apple.Safari")
        #expect(f.settings.appProfiles.map(\.bundleIdentifier) == ["com.apple.Safari"])
    }

    @Test("picking a bundled app selects it, says so and writes nothing")
    func pickingBundledSelects() {
        let picker = FakeApplicationPicker(result: .picked(LauncherApp(bundleIdentifier: "com.apple.Finder", name: "Finder")!))
        let f = makeFixture(bundled: [finderProfile], picker: picker)
        f.model.addProfile()
        #expect(f.model.selectedProfile?.isBundled == true)
        #expect(f.model.infoMessage == AppProfilesSettingsModel.existingProfileMessage(name: "Finder"))
        #expect(f.settings.appProfiles.isEmpty)
    }

    @Test("picking an app with a stored profile selects it and says so")
    func pickingExistingSelects() {
        let picker = FakeApplicationPicker(result: .picked(safari))
        let f = makeFixture(picker: picker)
        f.model.addProfile()
        f.model.select(nil)
        picker.result = .picked(LauncherApp(bundleIdentifier: "com.apple.safari", name: "Safari")!)
        f.model.addProfile()
        #expect(f.model.selectedProfile?.bundleIdentifier == "com.apple.Safari")
        #expect(f.model.infoMessage != nil)
        #expect(f.settings.appProfiles.count == 1)
    }

    @Test("an invalid pick sets an error, a cancelled pick changes nothing")
    func invalidAndCancelled() {
        let picker = FakeApplicationPicker(result: .invalid)
        let f = makeFixture(picker: picker)
        f.model.addProfile()
        #expect(f.model.errorMessage == AppMenuSettingsModel.invalidAppMessage)
        picker.result = .cancelled
        f.model.select(nil)
        f.model.addProfile()
        #expect(f.model.selectedID == nil)
        #expect(f.settings.appProfiles.isEmpty)
    }

    @Test("renaming persists, an empty name is refused with a hint")
    func renaming() {
        let f = makeFixture()
        addSafari(f)
        f.model.renameSelectedProfile(to: "Browser")
        #expect(f.settings.appProfiles.first?.name == "Browser")
        f.model.renameSelectedProfile(to: "   ")
        #expect(f.settings.appProfiles.first?.name == "Browser")
        #expect(f.model.nameError == AppProfilesSettingsModel.emptyNameHint)
        f.model.renameSelectedProfile(to: "Web")
        #expect(f.model.nameError == nil)
        f.model.renameSelectedProfile(to: "")
        f.model.select(nil)
        #expect(f.model.nameError == nil)
    }

    @Test("deleting selects the neighbour and persists")
    func deleteSelectsNeighbour() {
        let f = makeFixture()
        f.settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        f.settings.addAppProfile(LauncherApp(bundleIdentifier: "com.apple.Mail", name: "Mail")!, reservedBundleIdentifiers: [])
        f.model.select("com.apple.mail")
        f.model.deleteSelectedProfile()
        #expect(f.settings.appProfiles.map(\.bundleIdentifier) == ["com.apple.Safari"])
        #expect(f.model.selectedID == "com.apple.safari")
    }

    @Test("deleting the last profile leaves nothing selected")
    func deleteLastSelectsNothing() {
        let f = makeFixture()
        addSafari(f)
        f.model.deleteSelectedProfile()
        #expect(f.model.selectedID == nil)
        #expect(f.settings.appProfiles.isEmpty)
    }

    @Test("rows of a bundled profile follow hint order with titles")
    func bundledRowsInOrder() {
        let f = makeFixture(bundled: [finderProfile])
        f.model.select("com.apple.finder")
        let expected = [Gesture(.left), Gesture(.down)].sorted { Gesture.precedesInHints($0, $1) }
        #expect(f.model.rows.map(\.gesture) == expected)
        #expect(f.model.rows.first { $0.gesture == Gesture(.down) }?.actionTitle == "Get Info")
    }

    @Test("an override caption names the global action of the gesture")
    func overrideCaption() {
        let f = makeFixture()
        addSafari(f)
        f.settings.setAppProfileBinding(.builtIn(.redo), for: Gesture(.left), bundleIdentifier: "com.apple.Safari")
        f.settings.setAppProfileBinding(.builtIn(.undo), for: Gesture(.up), bundleIdentifier: "com.apple.Safari")
        let overrideRow = f.model.rows.first { $0.gesture == Gesture(.left) }
        let plainRow = f.model.rows.first { $0.gesture == Gesture(.up) }
        #expect(overrideRow?.caption == AppProfilesSettingsModel.overridesCaption(
            globalTitle: ActionPresentation.title(for: GestureAction.back)
        ))
        #expect(plainRow?.caption == nil)
    }

    @Test("a stored unknown shortcut shows as a missing shortcut row")
    func missingShortcutRow() {
        let json = Data(#"{"appProfiles":[{"bundleIdentifier":"com.apple.Safari","name":"Safari","bindingOverrides":[{"gesture":["down"],"userShortcut":"gone"}]}]}"#.utf8)
        let f = makeFixture(storageData: json)
        f.model.select("com.apple.safari")
        #expect(f.model.rows.first?.state == .missingShortcut)
    }

    @Test("the duplicate dialog appears only when the profile already uses the action")
    func duplicateOnlyWithinProfile() {
        let f = makeFixture()
        addSafari(f)
        f.settings.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        f.settings.setAppProfileBinding(.builtIn(.redo), for: Gesture(.up, .left), bundleIdentifier: "com.apple.Safari")
        // `back` is a global binding on ←, but not in this profile: no dialog.
        f.model.setAction(.builtIn(.back), for: Gesture(.down, .up))
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.settings.appProfiles.first?.bindingOverrides[Gesture(.down, .up)] == .bound(.builtIn(.back)))
        // `redo` is used on ↑← in this profile: dialog.
        f.model.setAction(.builtIn(.redo), for: Gesture(.down, .up))
        #expect(f.model.pendingDuplicate?.otherGestures == [Gesture(.up, .left)])
    }

    @Test("removing a binding deletes it, resetting is a no-op")
    func removeAndReset() {
        let f = makeFixture()
        addSafari(f)
        f.settings.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        f.model.resetBinding(for: Gesture(.down, .up))
        #expect(f.settings.appProfiles.first?.bindingOverrides.count == 1)
        f.model.removeBinding(for: Gesture(.down, .up))
        #expect(f.settings.appProfiles.first?.bindingOverrides.isEmpty == true)
    }

    @Test("picking an app on a user profile row binds activateApp")
    func pickAppOnUserProfileRow() {
        let notes = LauncherApp(bundleIdentifier: "com.apple.Notes", name: "Notes")!
        let f = makeFixture(activateAppPicker: FakeApplicationPicker(result: .picked(notes)))
        addSafari(f)
        let gesture = Gesture(.left)
        f.settings.setAppProfileBinding(.builtIn(.undo), for: gesture, bundleIdentifier: "com.apple.Safari")
        f.model.pickAppToActivate(for: gesture)
        #expect(f.settings.appProfiles.first?.bindingOverrides[gesture] == .bound(.activateApp(notes)))
        #expect(f.model.rows.first { $0.gesture == gesture }?.actionTitle == "App aktivieren: Notes")
    }

    @Test("picking an app is ignored if the selected profile changed while the picker was open")
    func pickAppIgnoredAfterSelectionChange() {
        let deferred = DeferredApplicationPicker()
        let notes = LauncherApp(bundleIdentifier: "com.apple.Notes", name: "Notes")!
        let f = makeFixture(bundled: [finderProfile], activateAppPicker: deferred)
        addSafari(f)
        let gesture = Gesture(.left)
        f.settings.setAppProfileBinding(.builtIn(.undo), for: gesture, bundleIdentifier: "com.apple.Safari")
        f.model.pickAppToActivate(for: gesture)
        f.model.select("com.apple.finder")
        deferred.complete(with: .picked(notes))
        #expect(f.settings.appProfiles.first?.bindingOverrides[gesture] == .bound(.builtIn(.undo)))
        #expect(f.model.rows.first { $0.gesture == gesture }?.state == .standard)
    }

    @Test("picking an app on a bundled profile row stores a bundled override")
    func pickAppOnBundledProfileRow() {
        let notes = LauncherApp(bundleIdentifier: "com.apple.Notes", name: "Notes")!
        let f = makeFixture(bundled: [finderProfile], activateAppPicker: FakeApplicationPicker(result: .picked(notes)))
        f.model.select("com.apple.finder")
        let gesture = Gesture(.left)
        f.model.pickAppToActivate(for: gesture)
        let row = f.model.rows.first { $0.gesture == gesture }
        #expect(row?.state == .changed)
        #expect(row?.actionTitle == "App aktivieren: Notes")
    }

    @Test("cancelled and invalid app picks behave safely on a row")
    func pickAppCancelledAndInvalid() {
        let picker = FakeApplicationPicker(result: .cancelled)
        let f = makeFixture(activateAppPicker: picker)
        addSafari(f)
        let gesture = Gesture(.left)
        f.settings.setAppProfileBinding(.builtIn(.undo), for: gesture, bundleIdentifier: "com.apple.Safari")

        f.model.pickAppToActivate(for: gesture)
        #expect(f.model.hint == nil)
        #expect(f.settings.appProfiles.first?.bindingOverrides[gesture] == .bound(.builtIn(.undo)))

        picker.result = .invalid
        f.model.pickAppToActivate(for: gesture)
        #expect(f.model.hint == .init(target: .row(gesture), text: AppMenuSettingsModel.invalidAppMessage, isError: true))
    }

    @Test("picking an app is ignored when a bundled profile is switched off")
    func pickAppIgnoredWhenBundledDisabled() {
        let notes = LauncherApp(bundleIdentifier: "com.apple.Notes", name: "Notes")!
        let picker = FakeApplicationPicker(result: .picked(notes))
        let f = makeFixture(bundled: [finderProfile], activateAppPicker: picker)
        f.model.select("com.apple.finder")
        f.model.setSelectedProfileEnabled(false)
        f.model.pickAppToActivate(for: Gesture(.left))
        #expect(picker.requests == 0)
    }

    @Test("picking the same app on a second profile row opens the duplicate dialog")
    func pickSameAppOnSecondRowAsksDuplicate() {
        let notesUpper = LauncherApp(bundleIdentifier: "COM.APPLE.NOTES", name: "Notes App")!
        let notesLower = LauncherApp(bundleIdentifier: "com.apple.notes", name: "Notes")!
        let picker = FakeApplicationPicker(result: .picked(notesUpper))
        let f = makeFixture(activateAppPicker: picker)
        addSafari(f)
        f.settings.setAppProfileBinding(.builtIn(.undo), for: Gesture(.left), bundleIdentifier: "com.apple.Safari")
        f.settings.setAppProfileBinding(.builtIn(.redo), for: Gesture(.right), bundleIdentifier: "com.apple.Safari")

        f.model.pickAppToActivate(for: Gesture(.left))
        picker.result = .picked(notesLower)
        f.model.pickAppToActivate(for: Gesture(.right))
        #expect(f.model.pendingDuplicate?.otherGestures == [Gesture(.left)])
    }

    @Test("a refused name keeps its error until the next edit or commit")
    func nameErrorLifetime() {
        let f = makeFixture()
        addSafari(f)
        #expect(f.model.commitName("   ") == "Safari")
        #expect(f.model.nameError == AppProfilesSettingsModel.emptyNameHint)
        // The field shows the stored name again; that is not an edit of the user.
        f.model.nameDraftChanged("Safari")
        #expect(f.model.nameError == AppProfilesSettingsModel.emptyNameHint)
        f.model.nameDraftChanged("Safar")
        #expect(f.model.nameError == nil)

        _ = f.model.commitName("")
        #expect(f.model.commitName("Safari") == "Safari")
        #expect(f.model.nameError == nil)
    }
}

@MainActor
private final class DeferredApplicationPicker: ApplicationPicker {
    private var completion: (@MainActor (ApplicationPickResult) -> Void)?

    func pickApplication(completion: @escaping @MainActor (ApplicationPickResult) -> Void) {
        self.completion = completion
    }

    func complete(with result: ApplicationPickResult) {
        completion?(result)
        completion = nil
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(AppProfilesSettingsModel.addButton == "Add App …")
            #expect(AppProfilesSettingsModel.bundledOffCaption == "bundled, off")
            #expect(AppProfilesSettingsModel.deleteConfirmTitle(name: "Safari") == "Delete profile “Safari”?")
            #expect(AppProfilesSettingsModel.disabledNote(name: "Safari") == "Profile off: In Safari only the global gestures apply.")
        }
    }
}
