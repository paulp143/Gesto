import Foundation
import GestoCore
import Testing

@MainActor
@Suite("App profiles bundled settings model")
struct AppProfilesBundledTests {
    private struct Fixture {
        let storage: InMemorySettingsStorage
        let settings: SettingsModel
        let source: FakeGestureCaptureSource
        let picker: FakeApplicationPicker
        let model: AppProfilesSettingsModel
    }

    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let reloadWindow = CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.command])!)
    private let toggleTerminal = CustomAction(title: "Toggle Terminal", keys: KeyCombination(key: "`", modifiers: [.control])!)

    private var vscodeProfile: ActionProfile {
        ActionProfile(
            bundleIdentifier: "com.microsoft.VSCode",
            source: "com.microsoft.VSCode.json",
            bindings: ActionBindings([
                Gesture(.down, .up): .custom(reloadWindow),
                Gesture(.up, .down): .custom(toggleTerminal)
            ])
        )
    }

    private func makeFixture(
        bundled: [ActionProfile] = [],
        storageData: Data? = nil,
        picker: FakeApplicationPicker = FakeApplicationPicker()
    ) -> Fixture {
        let storage = InMemorySettingsStorage(data: storageData)
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        let controller = GestureCaptureController()
        let source = FakeGestureCaptureSource()
        controller.attach(source)
        let model = AppProfilesSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: controller,
            picker: picker,
            bundledProfiles: bundled,
            appName: { $0.lowercased() == "com.microsoft.vscode" ? "Visual Studio Code" : nil }
        )
        return Fixture(storage: storage, settings: settings, source: source, picker: picker, model: model)
    }

    @Test("selection of VS Code shows standard rows with titles and shortcuts")
    func selectionShowsStandardRows() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")

        #expect(f.model.rows.count == 2)
        #expect(f.model.rows.allSatisfy { $0.state == .standard })
        #expect(f.model.rows.allSatisfy { !$0.canResetToDefault })

        let reloadRow = f.model.rows.first { $0.gesture == Gesture(.down, .up) }
        #expect(reloadRow?.actionTitle == "Reload Window")
        #expect(reloadRow?.shortcutText != nil)

        let terminalRow = f.model.rows.first { $0.gesture == Gesture(.up, .down) }
        #expect(terminalRow?.actionTitle == "Toggle Terminal")
        #expect(terminalRow?.shortcutText != nil)
    }

    @Test("choiceGroups starts with profile shortcuts for bundled profile; user profile has none")
    func choiceGroupsProfileShortcuts() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")

        let firstGroup = f.model.choiceGroups.first
        #expect(firstGroup?.title == AppProfilesSettingsModel.groupProfileShortcuts)
        #expect(firstGroup?.choices.map(\.title) == ["Toggle Terminal", "Reload Window"])

        f.settings.addAppProfile(safari, reservedBundleIdentifiers: ["com.microsoft.vscode"])
        f.model.select("com.apple.safari")
        #expect(!f.model.choiceGroups.contains { $0.title == AppProfilesSettingsModel.groupProfileShortcuts })
    }

    @Test("setAction marks row changed with default caption and canResetToDefault")
    func setActionChanged() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")

        f.model.setAction(.builtIn(.undo), for: Gesture(.down, .up))
        let row = f.model.rows.first { $0.gesture == Gesture(.down, .up) }
        #expect(row?.state == .changed)
        #expect(row?.canResetToDefault == true)
        #expect(row?.caption == GlobalBindingsSettingsModel.changedCaption(defaultTitle: "Reload Window"))
    }

    @Test("resetBinding restores a changed row to standard")
    func resetBindingRestoresStandard() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")

        f.model.setAction(.builtIn(.undo), for: Gesture(.down, .up))
        #expect(f.model.rows.first { $0.gesture == Gesture(.down, .up) }?.state == .changed)

        f.model.resetBinding(for: Gesture(.down, .up))
        let row = f.model.rows.first { $0.gesture == Gesture(.down, .up) }
        #expect(row?.state == .standard)
        #expect(row?.canResetToDefault == false)
        #expect(row?.caption == AppProfilesSettingsModel.overridesCaption(
            globalTitle: ActionPresentation.title(for: GestureAction.screenshot)
        ))
    }

    @Test("removeBinding marks row removed; resetBinding restores it")
    func removeAndRestoreBinding() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")

        f.model.removeBinding(for: Gesture(.down, .up))
        let removedRow = f.model.rows.first { $0.gesture == Gesture(.down, .up) }
        #expect(removedRow?.state == .removed)
        #expect(removedRow?.caption == GlobalBindingsSettingsModel.removedCaption(defaultTitle: "Reload Window"))
        #expect(removedRow?.actionTitle == "Reload Window")

        f.model.resetBinding(for: Gesture(.down, .up))
        let restoredRow = f.model.rows.first { $0.gesture == Gesture(.down, .up) }
        #expect(restoredRow?.state == .standard)
        #expect(restoredRow?.actionTitle == "Reload Window")
    }

    @Test("duplicate confirmation only appears when the profile already uses the action")
    func duplicateConfirmation() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")

        // Reload Window is on Gesture(.down, .up). Setting it on Gesture(.up, .down) triggers duplicate.
        f.model.setAction(.profileShortcut(title: "Reload Window"), for: Gesture(.up, .down))
        #expect(f.model.pendingDuplicate != nil)
        #expect(f.model.pendingDuplicate?.otherGestures == [Gesture(.down, .up)])

        f.model.cancelDuplicate()
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.duplicateCancelledHint)

        // Confirming duplicate commits the binding on the second gesture too.
        f.model.setAction(.profileShortcut(title: "Reload Window"), for: Gesture(.up, .down))
        #expect(f.model.pendingDuplicate != nil)
        f.model.confirmDuplicate()
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.model.rows.first { $0.gesture == Gesture(.up, .down) }?.actionTitle == "Reload Window")
        #expect(f.model.rows.first { $0.gesture == Gesture(.up, .down) }?.state == .changed)

        // Setting an unused action (.builtIn(.undo)) does not trigger duplicate.
        f.model.setAction(.builtIn(.undo), for: Gesture(.up, .down))
        #expect(f.model.pendingDuplicate == nil)
    }

    @Test("stored unknown shortcut title becomes missingShortcut")
    func missingShortcutTitle() throws {
        var s = GestoSettings()
        s.appProfiles = [
            StoredAppProfile(
                bundleIdentifier: "com.microsoft.VSCode",
                name: "VS Code",
                bindingOverrides: [Gesture(.right): .bound(.profileShortcut(title: "Unknown Command"))]
            )!
        ]
        let data = try JSONEncoder().encode(s)
        let f = makeFixture(bundled: [vscodeProfile], storageData: data)

        f.model.select("com.microsoft.vscode")
        let row = f.model.rows.first { $0.gesture == Gesture(.right) }
        #expect(row?.state == .missingShortcut)
        #expect(row?.caption == GlobalBindingsSettingsModel.missingShortcutCaption)
    }

    @Test("ProfileItem.hasChanges and isEnabled follow settings")
    func profileItemHasChangesAndIsEnabled() {
        let f = makeFixture(bundled: [vscodeProfile])
        let base = BundledProfileBase(vscodeProfile)

        var item = f.model.profiles.first { $0.id == "com.microsoft.vscode" }
        #expect(item?.isEnabled == true)
        #expect(item?.hasChanges == false)

        _ = f.settings.setBundledProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), base: base)
        item = f.model.profiles.first { $0.id == "com.microsoft.vscode" }
        #expect(item?.isEnabled == true)
        #expect(item?.hasChanges == true)

        f.settings.setBundledProfileEnabled(false, base: base)
        item = f.model.profiles.first { $0.id == "com.microsoft.vscode" }
        #expect(item?.isEnabled == false)
        #expect(item?.hasChanges == true)
    }

    @Test("setSelectedProfileEnabled(false) updates isSelectedProfileEnabled, canEditSelectedProfile, drops a pending duplicate and persists")
    func setSelectedProfileEnabledFalse() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")
        f.model.setAction(.profileShortcut(title: "Reload Window"), for: Gesture(.up, .down))
        #expect(f.model.pendingDuplicate != nil)

        f.model.setSelectedProfileEnabled(false)
        #expect(!f.model.isSelectedProfileEnabled)
        #expect(!f.model.canEditSelectedProfile)
        #expect(f.model.newGestureScope == nil)
        #expect(f.model.pendingDuplicate == nil)

        // Persists to storage
        let reloaded = SettingsStore(storage: f.storage).settings
        let base = BundledProfileBase(vscodeProfile)
        #expect(!reloaded.isBundledProfileEnabled(base))
    }

    @Test("setSelectedProfileEnabled is refused while recording")
    func setSelectedProfileEnabledRefusedWhileRecording() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")
        f.model.toggleRecording(for: .row(Gesture(.up, .down)))
        #expect(f.model.isRecording)

        f.model.setSelectedProfileEnabled(false)
        #expect(f.model.isSelectedProfileEnabled)
        #expect(f.model.isRecording)
    }

    @Test("canResetSelectedProfile is false initially, true after change or disabling")
    func canResetSelectedProfileChanges() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")
        #expect(!f.model.canResetSelectedProfile)

        f.model.setAction(.builtIn(.undo), for: Gesture(.down, .up))
        #expect(f.model.canResetSelectedProfile)

        f.model.resetBinding(for: Gesture(.down, .up))
        #expect(!f.model.canResetSelectedProfile)

        f.model.setSelectedProfileEnabled(false)
        #expect(f.model.canResetSelectedProfile)
    }

    @Test("resetSelectedProfileToFactory restores rows, enables profile, removes diff and cancels active recording")
    func resetSelectedProfileToFactory() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")
        f.model.setAction(.builtIn(.undo), for: Gesture(.down, .up))
        f.model.setSelectedProfileEnabled(false)
        #expect(!f.model.isSelectedProfileEnabled)
        #expect(f.model.rows.first { $0.gesture == Gesture(.down, .up) }?.state == .changed)

        // Start a recording on another profile or row
        f.model.setSelectedProfileEnabled(true)
        f.model.toggleRecording(for: .row(Gesture(.up, .down)))
        #expect(f.model.isRecording)
        let cancelBefore = f.source.cancelCount

        f.model.resetSelectedProfileToFactory()
        #expect(f.source.cancelCount == cancelBefore + 1)
        #expect(!f.model.isRecording)
        #expect(f.model.isSelectedProfileEnabled)
        #expect(!f.model.canResetSelectedProfile)
        #expect(f.model.rows.allSatisfy { $0.state == .standard })
        let base = BundledProfileBase(vscodeProfile)
        #expect(!f.settings.bundledProfileHasChanges(base))
    }

    @Test("user profile is unaffected by setSelectedProfileEnabled and resetSelectedProfileToFactory")
    func userProfileUnaffectedByBundledMethods() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.settings.addAppProfile(safari, reservedBundleIdentifiers: ["com.microsoft.vscode"])
        f.model.select("com.apple.safari")

        #expect(f.model.isSelectedProfileEnabled)
        #expect(!f.model.canResetSelectedProfile)
        #expect(f.model.canEditSelectedProfile)

        f.model.setSelectedProfileEnabled(false)
        #expect(f.model.isSelectedProfileEnabled)
        #expect(f.model.canEditSelectedProfile)

        f.model.resetSelectedProfileToFactory()
        #expect(f.model.isSelectedProfileEnabled)
    }

    @Test("choiceGroups omits profile shortcuts section when bundled profile has no custom shortcuts")
    func choiceGroupsOmitsEmptyProfileShortcuts() {
        let builtInOnly = ActionProfile(
            bundleIdentifier: "com.apple.TextEdit",
            source: "com.apple.TextEdit.json",
            bindings: ActionBindings([Gesture(.down, .up): .builtIn(.undo)])
        )
        let f = makeFixture(bundled: [builtInOnly])
        f.model.select("com.apple.textedit")

        #expect(!f.model.choiceGroups.contains { $0.id == "profileShortcuts" })
    }

    @Test("editing methods are refused when bundled profile is disabled")
    func disabledProfileRefusesEdits() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")
        f.model.setAction(.builtIn(.undo), for: Gesture(.down, .up))
        f.model.setSelectedProfileEnabled(false)

        f.model.setAction(.builtIn(.redo), for: Gesture(.up, .down))
        #expect(f.model.rows.first { $0.gesture == Gesture(.up, .down) }?.state == .standard)

        f.model.removeBinding(for: Gesture(.up, .down))
        #expect(f.model.rows.first { $0.gesture == Gesture(.up, .down) }?.state == .standard)

        f.model.resetBinding(for: Gesture(.down, .up))
        #expect(f.model.rows.first { $0.gesture == Gesture(.down, .up) }?.state == .changed)
    }

    @Test("resetSelectedProfileToFactory works while disabled and re-enables profile")
    func resetSelectedProfileToFactoryWhileDisabled() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.model.select("com.microsoft.vscode")
        f.model.setAction(.builtIn(.undo), for: Gesture(.down, .up))
        f.model.setSelectedProfileEnabled(false)
        #expect(!f.model.isSelectedProfileEnabled)

        f.model.resetSelectedProfileToFactory()
        #expect(f.model.isSelectedProfileEnabled)
        #expect(!f.model.canResetSelectedProfile)
        #expect(f.model.rows.allSatisfy { $0.state == .standard })
        let reloaded = SettingsStore(storage: f.storage).settings
        #expect(reloaded.isBundledProfileEnabled(BundledProfileBase(vscodeProfile)))
        #expect(!reloaded.bundledProfileHasChanges(BundledProfileBase(vscodeProfile)))
    }

    // MARK: - Templates (issue #79)

    private var profileWithTemplates: ActionProfile {
        let closeAll = CustomAction(title: "Close All Tabs", keys: KeyCombination(key: "w", modifiers: [.option, .command])!)
        let stop = CustomAction(title: "Stop Loading", keys: KeyCombination(special: .escape, modifiers: [])!)
        return ActionProfile(
            bundleIdentifier: "com.brave.Browser",
            source: "com.brave.Browser.json",
            bindings: ActionBindings([
                Gesture(.up, .left): .custom(CustomAction(title: "Previous Tab", keys: KeyCombination(special: .leftArrow, modifiers: [.option, .command])!))
            ]),
            templates: ActionBindings([
                Gesture(.left, .down): .custom(closeAll),
                Gesture(.down, .left): .custom(stop),
            ])
        )
    }

    @Test("template rows show as template with caption, nil reference, and not recordable")
    func templateRowsShowAsTemplate() {
        let f = makeFixture(bundled: [profileWithTemplates])
        f.model.select("com.brave.browser")

        let row = f.model.rows.first { $0.gesture == Gesture(.left, .down) }
        #expect(row?.state == .template)
        #expect(row?.caption == "Vorlage: Close All Tabs (aus)")
        #expect(row?.reference == nil)
        #expect(row?.isRecordable == false)
    }

    @Test("activateTemplate adds row and sets saved hint")
    func activateTemplateAddsRow() {
        let f = makeFixture(bundled: [profileWithTemplates])
        f.model.select("com.brave.browser")

        let gesture = Gesture(.left, .down)
        f.model.activateTemplate(for: gesture)

        let row = f.model.rows.first { $0.gesture == gesture }
        #expect(row?.state == .added)
        #expect(row?.actionTitle == "Close All Tabs")
        #expect(f.model.hint == GlobalBindingsSettingsModel.Hint(
            target: .row(gesture),
            text: GlobalBindingsSettingsModel.savedHint(gesture: gesture.description, actionTitle: "Close All Tabs"),
            isError: false
        ))
    }

    @Test("removing an activated template returns it to template state")
    func removeActivatedTemplateReturnsToTemplate() {
        let f = makeFixture(bundled: [profileWithTemplates])
        f.model.select("com.brave.browser")
        let gesture = Gesture(.left, .down)

        f.model.activateTemplate(for: gesture)
        #expect(f.model.rows.first { $0.gesture == gesture }?.state == .added)

        f.model.removeBinding(for: gesture)
        let row = f.model.rows.first { $0.gesture == gesture }
        #expect(row?.state == .template)
        #expect(row?.reference == nil)
    }

    @Test("factory reset returns activated templates to template state")
    func factoryResetReturnsTemplates() {
        let f = makeFixture(bundled: [profileWithTemplates])
        f.model.select("com.brave.browser")

        f.model.activateTemplate(for: Gesture(.left, .down))
        f.model.activateTemplate(for: Gesture(.down, .left))
        f.model.resetSelectedProfileToFactory()

        #expect(f.model.rows.first { $0.gesture == Gesture(.left, .down) }?.state == .template)
        #expect(f.model.rows.first { $0.gesture == Gesture(.down, .left) }?.state == .template)
    }

    @Test("choiceGroups include template titles")
    func choiceGroupsIncludeTemplateTitles() {
        let f = makeFixture(bundled: [profileWithTemplates])
        f.model.select("com.brave.browser")

        let group = f.model.choiceGroups.first { $0.id == "profileShortcuts" }
        #expect(group?.choices.map(\.title).contains("Close All Tabs") == true)
        #expect(group?.choices.map(\.title).contains("Stop Loading") == true)
    }

    @Test("activateTemplate is refused while profile is switched off")
    func activateTemplateRefusedWhileProfileOff() {
        let f = makeFixture(bundled: [profileWithTemplates])
        f.model.select("com.brave.browser")
        f.model.setSelectedProfileEnabled(false)

        let gesture = Gesture(.left, .down)
        f.model.activateTemplate(for: gesture)
        #expect(f.model.rows.first { $0.gesture == gesture }?.state == .template)
        #expect(f.model.hint == nil)
    }

    @Test("hand-made Brave user profile is listed once as bundled with changed row and appName")
    func handMadeBraveProfileListedOnceAsBundled() throws {
        let keys = try #require(KeyCombination(key: "1", modifiers: [.command]))
        let shortcut = try #require(UserShortcut(id: "u1", title: "My Prev Tab", keys: keys))
        let storedProfile = try #require(StoredAppProfile(
            bundleIdentifier: "com.brave.Browser",
            name: "Custom Stored Name",
            bindingOverrides: [Gesture(.up, .left): .bound(.userShortcut(id: shortcut.id))],
            isEnabled: true
        ))
        let initialSettings = GestoSettings(userShortcuts: [shortcut], appProfiles: [storedProfile])
        let data = try JSONEncoder().encode(initialSettings)

        let storage = InMemorySettingsStorage(data: data)
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        let controller = GestureCaptureController()
        controller.attach(FakeGestureCaptureSource())
        let model = AppProfilesSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: controller,
            picker: FakeApplicationPicker(),
            bundledProfiles: [profileWithTemplates],
            appName: { $0.lowercased() == "com.brave.browser" ? "Brave Browser" : nil }
        )

        #expect(model.profiles.count == 1)
        let item = try #require(model.profiles.first)
        #expect(item.isBundled)
        #expect(item.hasChanges)
        #expect(item.name == "Brave Browser")

        model.select(item.id)
        let row = model.rows.first { $0.gesture == Gesture(.up, .left) }
        #expect(row?.state == .changed)
        #expect(row?.actionTitle == "My Prev Tab")
    }

    @Test("a new gesture has a scope only for a selected profile that can be changed")
    func newGestureScope() {
        let f = makeFixture(bundled: [vscodeProfile])
        f.settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        let base = BundledProfileBase(vscodeProfile)
        f.model.select("com.apple.safari")
        #expect(f.model.newGestureScope == .userProfile(bundleIdentifier: "com.apple.safari"))
        f.model.select("com.microsoft.vscode")
        #expect(f.model.newGestureScope == .bundledProfile(base))
        f.model.select(nil)
        #expect(f.model.newGestureScope == nil)
        f.model.select("com.microsoft.vscode")
        f.model.setSelectedProfileEnabled(false)
        #expect(f.model.newGestureScope == nil)
        f.model.setSelectedProfileEnabled(true)
        #expect(f.model.newGestureScope == .bundledProfile(base))
    }
}
