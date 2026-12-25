import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("User shortcuts settings model")
struct UserShortcutsSettingsModelTests {
    private struct Fixture {
        let storage: InMemorySettingsStorage
        let settings: SettingsModel
        let fake: FakeShortcutKeyDriver
        let model: UserShortcutsSettingsModel
    }

    private let keysR = KeyCombination(key: "r", modifiers: [.command, .shift])!
    private let keysK = KeyCombination(key: "k", modifiers: [.control])!

    private func makeFixture() -> Fixture {
        let storage = InMemorySettingsStorage()
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        let fake = FakeShortcutKeyDriver()
        var counter = 0
        let model = UserShortcutsSettingsModel(
            settings: settings,
            bundledBundleIdentifiers: ["com.microsoft.VSCode"],
            driver: fake.driver,
            makeID: {
                counter += 1
                return "s\(counter)"
            }
        )
        return Fixture(storage: storage, settings: settings, fake: fake, model: model)
    }

    private func keysText(_ keys: KeyCombination) -> String {
        ActionShortcut(keys: keys)!.displayText
    }

    /// Creates shortcut "s1" named "Neu laden" with ⇧⌘R.
    private func addShortcut(_ f: Fixture, title: String = "Neu laden") {
        f.model.draftTitle = title
        f.model.toggleRecording(for: .draft)
        f.fake.send(.key(character: "r", modifiers: [.command, .shift]))
        f.model.addDraft()
    }

    @Test("recording installs the monitor, cancel removes it")
    func recordingInstallsAndCancelRemovesMonitor() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        #expect(f.fake.isInstalled)
        #expect(f.model.hint?.text == UserShortcutsSettingsModel.recordingPrompt)

        f.model.cancelRecording()
        #expect(f.fake.removeCount == 1)
        #expect(f.model.isRecording == false)
        #expect(f.model.hint == nil)
    }

    @Test("toggling the same target cancels the recording")
    func toggleSameTargetCancels() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.model.toggleRecording(for: .draft)
        #expect(f.model.isRecording == false)
        #expect(f.fake.removeCount == 1)
    }

    @Test("switching the target removes the previous monitor")
    func switchingTargetRemovesPreviousMonitor() {
        let f = makeFixture()
        f.settings.addUserShortcut(title: "Neu laden", keys: keysR, id: "s1")
        f.model.toggleRecording(for: .draft)
        f.model.toggleRecording(for: .row("s1"))
        #expect(f.fake.installCount == 2)
        #expect(f.fake.removeCount == 1)
        #expect(f.model.recordingTarget == .row("s1"))
    }

    @Test("an accepted key fills the draft and stops recording")
    func acceptedKeyFillsDraftAndStops() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        let swallowed = f.fake.send(.key(character: "r", modifiers: [.command, .shift]))
        #expect(swallowed)
        #expect(f.model.draftKeys == keysR)
        #expect(f.model.draftKeysText == keysText(keysR))
        #expect(f.model.isRecording == false)
        #expect(f.fake.isInstalled == false)
    }

    @Test("a key without ⌘ or ⌃ shows a hint and keeps recording")
    func missingModifierShowsHintAndKeepsRecording() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.fake.send(.key(character: "r", modifiers: [.shift]))
        #expect(f.model.hint == UserShortcutsSettingsModel.Hint(
            target: .draft, text: UserShortcutsSettingsModel.missingModifierHint, isError: true
        ))
        #expect(f.model.isRecording)
        #expect(f.model.draftKeys == nil)
        #expect(f.settings.userShortcuts.isEmpty)
    }

    @Test("an unsupported key shows the unsupported hint")
    func unsupportedKeyShowsHint() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.fake.send(.key(character: nil, modifiers: [.command]))
        #expect(f.model.hint?.text == UserShortcutsSettingsModel.unsupportedKeyHint)
        #expect(f.model.isRecording)
    }

    @Test("a reserved combination shows the hint with its glyphs")
    func reservedShowsHintWithGlyphs() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.fake.send(.key(character: "q", modifiers: [.command]))
        let glyphs = keysText(KeyCombination(key: "q", modifiers: [.command])!)
        #expect(f.model.hint?.text == UserShortcutsSettingsModel.reservedHint(glyphs))
        #expect(f.model.draftKeys == nil)
    }

    @Test("escape cancels the recording without a draft")
    func escapeCancelsRecording() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        let swallowed = f.fake.send(.escape)
        #expect(swallowed)
        #expect(f.model.isRecording == false)
        #expect(f.model.draftKeys == nil)
    }

    @Test("an unmodified arrow fills the draft")
    func unmodifiedArrowFillsDraft() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.fake.send(.special(.rightArrow, modifiers: []))
        #expect(f.model.draftKeysText == "→")
        #expect(f.model.isRecording == false)
    }

    @Test("command-Tab is accepted")
    func commandTabIsAccepted() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.fake.send(.special(.tab, modifiers: [.command]))
        #expect(f.model.draftKeysText == "⌘⇥")
    }

    @Test("command-Space is accepted")
    func commandSpaceIsAccepted() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.fake.send(.special(.space, modifiers: [.command]))
        #expect(f.model.draftKeysText == "⌘␣")
    }

    @Test("an unmodified space shows the missing modifier hint and keeps recording")
    func unmodifiedSpaceShowsMissingModifierHint() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.fake.send(.special(.space, modifiers: []))
        #expect(f.model.hint?.text == UserShortcutsSettingsModel.missingModifierHint)
        #expect(f.model.isRecording)
        #expect(f.model.draftKeys == nil)
    }

    @Test("re-recording a row stores a special key shortcut")
    func rerecordRowWithSpecialKey() throws {
        let f = makeFixture()
        addShortcut(f)
        let id = try #require(f.settings.userShortcuts.first?.id)
        f.model.toggleRecording(for: .row(id))
        f.fake.send(.special(.pageDown, modifiers: [.command]))
        #expect(f.settings.userShortcuts.first?.keys == KeyCombination(special: .pageDown, modifiers: [.command]))
    }

    @Test("the unsupported key hint names the special keys")
    func unsupportedKeyHintMentionsSpecialKeys() {
        #expect(UserShortcutsSettingsModel.unsupportedKeyHint == "Diese Taste geht nicht. Erlaubt sind Buchstaben, Ziffern, Satzzeichen, Pfeiltasten, Tab, Leertaste, Esc, Bild auf/ab, Pos1 und Ende.")
    }

    @Test("cancelling twice removes the monitor once")
    func cancelRecordingIsIdempotent() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.model.cancelRecording()
        f.model.cancelRecording()
        #expect(f.fake.removeCount == 1)
    }

    @Test("a failed install shows the unavailable hint")
    func failedInstallShowsUnavailableHint() {
        let f = makeFixture()
        f.fake.failsToInstall = true
        f.model.toggleRecording(for: .draft)
        #expect(f.model.isRecording == false)
        #expect(f.model.hint?.text == UserShortcutsSettingsModel.recordingUnavailable)
    }

    @Test("adding the draft stores the shortcut and clears the draft")
    func addDraftStoresShortcutAndClearsDraft() {
        let f = makeFixture()
        f.model.draftTitle = "Neu laden"
        f.model.toggleRecording(for: .draft)
        f.fake.send(.key(character: "r", modifiers: [.command, .shift]))
        #expect(f.model.canAddDraft)

        f.model.addDraft()
        #expect(f.settings.userShortcuts.map(\.title) == ["Neu laden"])
        #expect(f.model.draftTitle == "")
        #expect(f.model.draftKeys == nil)
        #expect(f.model.hint?.target == .row("s1"))
    }

    @Test("adding with an empty name is refused")
    func addDraftWithEmptyNameIsRefused() {
        let f = makeFixture()
        f.model.draftTitle = "   "
        f.model.toggleRecording(for: .draft)
        f.fake.send(.key(character: "r", modifiers: [.command, .shift]))
        #expect(f.model.canAddDraft == false)

        f.model.addDraft()
        #expect(f.settings.userShortcuts.isEmpty)
        #expect(f.model.hint?.text == UserShortcutsSettingsModel.emptyNameHint)
    }

    @Test("renaming updates the title")
    func renameUpdatesTitle() {
        let f = makeFixture()
        addShortcut(f)
        f.model.rename(id: "s1", to: "Neu")
        #expect(f.settings.userShortcuts.first?.title == "Neu")
    }

    @Test("renaming to an empty name keeps the old name and shows a hint")
    func renameToEmptyKeepsOldNameWithHint() {
        let f = makeFixture()
        addShortcut(f)
        f.model.rename(id: "s1", to: "  ")
        #expect(f.settings.userShortcuts.first?.title == "Neu laden")
        #expect(f.model.hint?.text == UserShortcutsSettingsModel.emptyNameHint)
    }

    @Test("re-recording a row updates the stored keys")
    func rerecordRowUpdatesStoredKeys() {
        let f = makeFixture()
        addShortcut(f)
        f.model.toggleRecording(for: .row("s1"))
        f.fake.send(.key(character: "k", modifiers: [.control]))
        #expect(f.settings.userShortcuts.first?.keys == keysK)
        #expect(f.model.hint?.target == .row("s1"))
        #expect(f.model.isRecording == false)
    }

    @Test("rows show how many gestures use the shortcut")
    func rowsShowUsage() {
        let f = makeFixture()
        addShortcut(f)
        #expect(f.model.rows.first?.usageText == nil)
        f.settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)
        #expect(f.model.rows.first?.usageText == "Auf 1 Geste")
    }

    @Test("deleting an unbound shortcut skips the confirmation")
    func deleteUnboundSkipsConfirmation() {
        let f = makeFixture()
        addShortcut(f)
        f.model.requestDelete(id: "s1")
        #expect(f.settings.userShortcuts.isEmpty)
        #expect(f.model.pendingDeletion == nil)
    }

    @Test("deleting a bound shortcut asks and counts the gestures")
    func deleteBoundAsksWithCount() {
        let f = makeFixture()
        addShortcut(f)
        f.settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)
        f.model.requestDelete(id: "s1")
        #expect(f.model.pendingDeletion == UserShortcutsSettingsModel.PendingDeletion(id: "s1", title: "Neu laden", usageCount: 1))
        #expect(f.settings.userShortcuts.count == 1)
    }

    @Test("confirming the deletion removes the shortcut and its bindings")
    func confirmDeleteRemovesShortcutAndBindings() {
        let f = makeFixture()
        addShortcut(f)
        f.settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)
        f.model.requestDelete(id: "s1")
        f.model.confirmDelete()
        #expect(f.settings.userShortcuts.isEmpty)
        #expect(f.settings.globalBindingOverrides[Gesture(.left)] == nil)
        #expect(f.model.pendingDeletion == nil)
    }

    @Test("cancelling the deletion changes nothing")
    func cancelDeleteChangesNothing() {
        let f = makeFixture()
        addShortcut(f)
        f.settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)
        f.model.requestDelete(id: "s1")
        f.model.cancelDelete()
        #expect(f.model.pendingDeletion == nil)
        #expect(f.settings.userShortcuts.count == 1)
        #expect(f.settings.userShortcutUsageCount(id: "s1") == 1)
    }

    @Test("an event after cancelling is ignored")
    func staleEventAfterCancelIsIgnored() {
        let f = makeFixture()
        f.model.toggleRecording(for: .draft)
        f.model.cancelRecording()
        let swallowed = f.fake.sendLate(.key(character: "r", modifiers: [.command]))
        #expect(swallowed == false)
        #expect(f.model.draftKeys == nil)
    }

    @Test("a late event from an earlier recording is ignored by the session guard")
    func staleEventFromEarlierRecordingIsIgnored() {
        let f = makeFixture()
        f.settings.addUserShortcut(title: "Neu laden", keys: keysR, id: "s1")
        f.model.toggleRecording(for: .draft)
        f.model.toggleRecording(for: .row("s1"))

        // Install 0 is the draft recording, which the switch to row s1 ended.
        let swallowed = f.fake.sendFromInstall(0, .key(character: "k", modifiers: [.control]))
        #expect(swallowed == false)
        #expect(f.model.draftKeys == nil)
        #expect(f.settings.userShortcuts.first?.keys == keysR)
        #expect(f.model.recordingTarget == .row("s1"))
    }

    @Test("deleting a bound shortcut cleans global, user and bundled bindings through the model")
    func deleteWithBundledAndUserProfileBindingsThroughModel() {
        let f = makeFixture()
        f.settings.addUserShortcut(title: "Neu laden", keys: keysR, id: "s1")
        f.settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)
        #expect(f.settings.addAppProfile(LauncherApp(bundleIdentifier: "com.example.app", name: "Example")!, reservedBundleIdentifiers: []))
        #expect(f.settings.setAppProfileBinding(.userShortcut(id: "s1"), for: Gesture(.down), bundleIdentifier: "com.example.app"))
        #expect(f.settings.setBundledProfileBinding(.userShortcut(id: "s1"), for: Gesture(.up, .left), base: vsCodeBase()))
        #expect(f.model.rows.first?.usageText == "Auf 3 Gesten")

        f.model.requestDelete(id: "s1")
        #expect(f.model.pendingDeletion?.usageCount == 3)
        f.model.confirmDelete()

        #expect(f.settings.settings.globalBindingOverrides[Gesture(.left)] == nil)
        #expect(f.settings.settings.appProfile(forBundleIdentifier: "com.example.app")?.bindingOverrides.isEmpty == true)
        #expect(f.settings.settings.bundledProfileHasChanges(vsCodeBase()) == false)
        #expect(f.model.rows.isEmpty)
    }

    private func vsCodeBase() -> BundledProfileBase {
        BundledProfileBase(ActionProfile(
            bundleIdentifier: "com.microsoft.VSCode",
            source: "com.microsoft.VSCode.json",
            bindings: ActionBindings([Gesture(.up, .left): .builtIn(.undo)])
        ))
    }

    @Test("the deletion message pluralizes the gesture count")
    func deletionMessagePluralizes() {
        let message = UserShortcutsSettingsModel.deletionMessage(
            .init(id: "x", title: "A", usageCount: 3)
        )
        #expect(message.contains("3 Gesten"))
        #expect(message.contains("werden diese Belegungen"))
    }

    @Test("addDraft returns the stored shortcut")
    func addDraftReturnsStoredShortcut() {
        let f = makeFixture()
        f.model.draftTitle = "Neu laden"
        f.model.toggleRecording(for: .draft)
        f.fake.send(.key(character: "r", modifiers: [.command, .shift]))
        let added = f.model.addDraft()
        #expect(added?.id == "s1")
        #expect(added?.title == "Neu laden")
        #expect(f.settings.userShortcuts.map(\.id) == ["s1"])
    }

    @Test("a shortcut added from the action menu is bound to its gesture")
    func menuFlowBindsNewShortcutToGesture() throws {
        let f = makeFixture()
        f.model.draftTitle = "Neu laden"
        f.model.toggleRecording(for: .draft)
        f.fake.send(.key(character: "r", modifiers: [.command, .shift]))
        let added = try #require(f.model.addDraft())

        let list = GlobalBindingsSettingsModel(settings: f.settings, defaults: .globalDefaults, capture: GestureCaptureController())
        list.setAction(.userShortcut(id: added.id), for: Gesture(.up, .down, .up))
        #expect(f.settings.settings.globalReference(for: Gesture(.up, .down, .up), defaults: .globalDefaults) == .userShortcut(id: "s1"))
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(UserShortcutsSettingsModel.sectionTitle == "Custom Keyboard Shortcuts")
            #expect(UserShortcutsSettingsModel.emptyNameHint == "Give the shortcut a name.")
            #expect(UserShortcutsSettingsModel.usageText(1) == "On 1 gesture")
            #expect(UserShortcutsSettingsModel.usageText(3) == "On 3 gestures")
            #expect(UserShortcutsSettingsModel.deletionTitle("Mute") == "Delete shortcut “Mute”?")
        }
    }
}

/// The section only manages shortcuts; new ones are made in the gesture dialog.
@MainActor
@Suite("User shortcuts section")
struct UserShortcutsSectionVisibilityTests {
    private let keys = KeyCombination(key: "k", modifiers: .command)!

    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private func makeModel(_ settings: SettingsModel) -> UserShortcutsSettingsModel {
        UserShortcutsSettingsModel(settings: settings, bundledBundleIdentifiers: [])
    }

    @Test func theSectionShowsOnlyWithShortcuts() {
        let settings = makeSettings()
        let model = makeModel(settings)
        #expect(!model.isSectionVisible)
        settings.addUserShortcut(title: "Mine", keys: keys, id: "mine")
        #expect(model.isSectionVisible)
        model.requestDelete(id: "mine")
        #expect(!model.isSectionVisible)
    }

    @Test func aShortcutThatLostItsGestureStays() {
        let settings = makeSettings()
        settings.addUserShortcut(title: "Mine", keys: keys, id: "mine")
        settings.setGlobalBinding(.userShortcut(id: "mine"), for: Gesture(.up), defaults: .globalDefaults)
        let dialog = NewGestureModel(scope: .global, settings: settings, defaults: .globalDefaults)
        dialog.append(.up)
        dialog.choose(.builtIn(.copy))
        dialog.isReplacing = true
        #expect(dialog.save())

        let model = makeModel(settings)
        #expect(model.isSectionVisible)
        #expect(model.rows.map(\.title) == ["Mine"])
        #expect(model.rows.first?.usageText == nil)
    }

    @Test func aFormWithTheSectionIsTallerWithAShortcutThanWithout() {
        _ = NSApplication.shared
        func height(_ settings: SettingsModel) -> CGFloat {
            let form = Form { UserShortcutsSection(model: makeModel(settings)) }
                .formStyle(.grouped)
                .frame(width: 500)
                .fixedSize(horizontal: false, vertical: true)
            let host = NSHostingView(rootView: form)
            host.layoutSubtreeIfNeeded()
            return host.fittingSize.height
        }
        let empty = makeSettings()
        let one = makeSettings()
        one.addUserShortcut(title: "Mine", keys: keys, id: "mine")
        #expect(height(one) > height(empty))
    }
}
