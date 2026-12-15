import Foundation
import GestoCore
import Testing

@MainActor
@Suite("Global bindings settings model")
struct GlobalBindingsSettingsModelTests {
    private struct Fixture {
        let storage: InMemorySettingsStorage
        let settings: SettingsModel
        let source: FakeGestureCaptureSource
        let controller: GestureCaptureController
        let model: GlobalBindingsSettingsModel
    }

    private func makeFixture(
        canCapture: Bool = true,
        userShortcuts: [UserShortcut] = [],
        appPicker: FakeApplicationPicker = FakeApplicationPicker()
    ) -> Fixture {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        if !userShortcuts.isEmpty {
            store.update { $0.userShortcuts = userShortcuts }
        }
        let settings = SettingsModel(store: store)
        let source = FakeGestureCaptureSource()
        source.canCapture = canCapture
        let controller = GestureCaptureController()
        controller.attach(source)
        let model = GlobalBindingsSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: controller,
            appPicker: appPicker
        )
        return Fixture(storage: storage, settings: settings, source: source, controller: controller, model: model)
    }

    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    // MARK: - Search (issue #177)

    @Test func anEmptyQueryKeepsEveryCard() {
        let f = makeFixture()
        #expect(f.model.cards(matching: GestureSearchQuery("")).map(\.id) == f.model.cards.map(\.id))
        #expect(f.model.cards(matching: GestureSearchQuery("   ")).map(\.id) == f.model.cards.map(\.id))
    }

    @Test func aQueryOfArrowsKeepsTheCardsWhoseGestureContainsThem() throws {
        let f = makeFixture()
        let card = try #require(f.model.cards.first { $0.row.gesture.directions.count >= 2 })
        let query = GestureSearchQuery(card.row.gesture.description)
        let result = f.model.cards(matching: query)
        #expect(result.contains { $0.id == card.id })
        for found in result {
            #expect(query.matches(gesture: found.row.gesture, actionTitle: found.row.actionTitle))
        }
        #expect(result.count < f.model.cards.count)
    }

    @Test func aQueryWithAnActionTitleFindsThatCard() throws {
        let f = makeFixture()
        let card = try #require(f.model.cards.first { !$0.row.actionTitle.isEmpty })
        let result = f.model.cards(matching: GestureSearchQuery(card.row.actionTitle))
        #expect(result.contains { $0.id == card.id })
    }

    @Test func aQueryWithoutAMatchKeepsNoCard() {
        let f = makeFixture()
        #expect(f.model.cards(matching: GestureSearchQuery("xyzxyzxyz")).isEmpty)
    }

    // MARK: - Ported Capture Tests

    @Test func aFreeGestureIsStoredAndReported() async {
        let f = makeFixture()
        f.model.newBindingAction = .system(.missionControl)
        f.model.toggleRecording()
        #expect(f.model.isRecording)
        #expect(f.model.recordingTarget == .newBinding)
        f.source.deliver(.gesture(Gesture(.up)))
        await settle()
        #expect(!f.model.isRecording)
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.settings.globalBindings(defaults: .globalDefaults).action(for: Gesture(.up)) == .system(.missionControl))
        #expect(f.model.hint == .init(
            target: .newBinding,
            text: "Gespeichert: ↑ für „Mission Control“.",
            isError: false
        ))
    }

    @Test func recordingTheOwnGestureAgainIsAcceptedIdempotently() async {
        let f = makeFixture()
        f.model.newBindingAction = .system(.volumeUp)
        f.settings.setGlobalBinding(.system(.volumeUp), for: Gesture(.up), defaults: .globalDefaults)
        f.model.toggleRecording()
        f.source.deliver(.gesture(Gesture(.up)))
        await settle()
        #expect(!f.model.isRecording)
        #expect(f.model.hint?.isError == false)
        #expect(f.model.hint?.text == "Gespeichert: ↑ für „Lautstärke erhöhen“.")
    }

    @Test func conflictWithDefaultActionReportsConflict() async {
        let f = makeFixture()
        f.model.newBindingAction = .system(.volumeUp)
        f.model.toggleRecording()
        f.source.deliver(.gesture(Gesture(.left))) // .left is .back
        await settle()
        #expect(!f.model.isRecording)
        #expect(f.model.hint == .init(
            target: .newBinding,
            text: "← ist bereits belegt mit „Zurück“. Nichts wurde geändert.",
            isError: true
        ))
    }

    @Test func conflictWithAppMenuReportsConflict() async {
        let f = makeFixture()
        f.model.newBindingAction = .system(.volumeUp)
        f.model.toggleRecording()
        f.source.deliver(.gesture(Gesture(.down))) // .down is .openAppMenu
        await settle()
        #expect(!f.model.isRecording)
        #expect(f.model.hint == .init(
            target: .newBinding,
            text: "↓ ist bereits belegt mit „App-Menü öffnen“. Nichts wurde geändert.",
            isError: true
        ))
    }

    @Test func clickReportsNoGesture() async {
        let f = makeFixture()
        f.model.toggleRecording()
        f.source.deliver(.click)
        await settle()
        #expect(f.model.hint?.isError == true)
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.noGestureHint(for: .secondaryButtonDrag))
    }

    @Test func overflowReportsTooManyDirections() async {
        let f = makeFixture()
        f.model.toggleRecording()
        f.source.deliver(.overflow)
        await settle()
        #expect(f.model.hint?.isError == true)
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.tooManyHint)
    }

    @Test func interruptedReportsInterrupted() async {
        let f = makeFixture()
        f.model.toggleRecording()
        f.source.deliver(.interrupted)
        await settle()
        #expect(f.model.hint?.isError == true)
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.interruptedHint)
    }

    @Test func unavailableReportsUnavailableHint() {
        let f = makeFixture(canCapture: false)
        f.model.toggleRecording()
        #expect(!f.model.isRecording)
        #expect(f.model.hint == .init(
            target: .newBinding,
            text: GlobalBindingsSettingsModel.unavailableHint,
            isError: true
        ))
    }

    @Test func cancellingDiscardsLateCallback() async {
        let f = makeFixture()
        f.model.toggleRecording()
        f.model.cancelRecording()
        #expect(!f.model.isRecording)
        f.source.deliver(.gesture(Gesture(.up)))
        await settle()
        #expect(f.settings.globalBindingOverrides.isEmpty)
        #expect(f.model.hint == nil)
    }

    @Test func secondStartReplacesFirstSession() async {
        let f = makeFixture()
        f.model.newBindingAction = .system(.missionControl)
        f.model.toggleRecording()
        f.model.toggleRecording() // cancels
        f.model.toggleRecording() // restarts
        #expect(f.model.isRecording)
        f.source.deliver(.gesture(Gesture(.up)))
        await settle()
        #expect(f.settings.globalBindings(defaults: .globalDefaults).action(for: Gesture(.up)) == .system(.missionControl))
    }

    @Test func cancelRecordingWithoutActiveRecordingIsNoOp() {
        let f = makeFixture()
        f.model.cancelRecording()
        #expect(!f.model.isRecording)
    }

    // MARK: - Row States, Duplicates, and Edits

    @Test func standardRowsInitialState() {
        let f = makeFixture()
        let rows = f.model.rows
        #expect(rows.count == ActionMap.globalDefaults.allReferences.count)
        #expect(rows.allSatisfy { $0.state == .standard })
        #expect(rows.contains { $0.id == "global.down" })

        let undoRow = rows.first { $0.gesture == Gesture(.up, .left) }
        #expect(undoRow?.actionTitle == "Rückgängig")
        #expect(undoRow?.shortcutText == "⌘Z")
        #expect(undoRow?.switchableAction == .undo)
        #expect(undoRow?.caption == nil)
    }

    @Test func duplicateConfirmationFlowOnSetAction() {
        let f = makeFixture()
        let gUpLeft = Gesture(.up, .left) // default is .undo
        // .redo is on .up, .right. Setting gUpLeft to .redo should prompt confirmation!
        f.model.setAction(.builtIn(.redo), for: gUpLeft)
        #expect(f.model.pendingDuplicate != nil)
        #expect(f.model.pendingDuplicate?.gesture == gUpLeft)
        #expect(f.model.pendingDuplicate?.reference == .builtIn(.redo))
        #expect(f.model.pendingDuplicate?.otherGestures == [Gesture(.up, .right)])
        #expect(f.model.pendingDuplicate?.target == .row(gUpLeft))
        #expect(f.settings.globalBindingOverrides[gUpLeft] == nil) // Nothing saved yet

        // Cancel duplicate
        f.model.cancelDuplicate()
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.settings.globalBindingOverrides[gUpLeft] == nil)
        #expect(f.model.hint == .init(target: .row(gUpLeft), text: GlobalBindingsSettingsModel.duplicateCancelledHint, isError: false))

        // Trigger duplicate again and confirm
        f.model.setAction(.builtIn(.redo), for: gUpLeft)
        #expect(f.model.pendingDuplicate != nil)
        f.model.confirmDuplicate()
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.settings.globalBindingOverrides[gUpLeft] == .bound(.builtIn(.redo)))

        let updatedRow = f.model.rows.first { $0.gesture == gUpLeft }
        #expect(updatedRow?.state == .changed)
        #expect(updatedRow?.caption == "geändert – Standard: Rückgängig")
    }

    @Test func setActionWithoutExistingGestureSavesImmediatelyWithoutDialog() {
        let f = makeFixture()
        let gUpLeft = Gesture(.up, .left)
        // .missionControl has no gesture by default
        f.model.setAction(.system(.missionControl), for: gUpLeft)
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.settings.globalBindingOverrides[gUpLeft] == .bound(.system(.missionControl)))

        let row = f.model.rows.first { $0.gesture == gUpLeft }
        #expect(row?.state == .changed)
        #expect(row?.switchableAction == nil)
        #expect(row?.shortcutText == nil)
    }

    @Test func setActionBackToDefaultRestoresStandardAndEmptiesDiff() {
        let f = makeFixture()
        let gLeft = Gesture(.left) // default .back
        f.model.setAction(.builtIn(.redo), for: gLeft)
        f.model.confirmDuplicate()
        #expect(f.model.hasChanges)

        f.model.setAction(.builtIn(.back), for: gLeft)
        #expect(!f.model.hasChanges)
        let row = f.model.rows.first { $0.gesture == gLeft }
        #expect(row?.state == .standard)
        #expect(row?.caption == nil)
    }

    @Test func removeBindingSetsRemovedAndResetBindingRestoresStandard() {
        let f = makeFixture()
        let gDown = Gesture(.down)
        f.model.removeBinding(for: gDown)

        let removedRow = f.model.rows.first { $0.gesture == gDown }
        #expect(removedRow?.state == .removed)
        #expect(removedRow?.reference == nil)
        #expect(removedRow?.caption == "entfernt – Standard: App-Menü öffnen")

        f.model.resetBinding(for: gDown)
        let restoredRow = f.model.rows.first { $0.gesture == gDown }
        #expect(restoredRow?.state == .standard)
        #expect(restoredRow?.reference == .builtIn(.openAppMenu))
    }

    @Test func recordingDuplicateActionFlowAndRemovingAddedRow() async {
        let f = makeFixture()
        f.model.newBindingAction = .builtIn(.back) // .back is on Gesture(.left)
        f.model.toggleRecording()
        let gFree = Gesture(.left, .down)
        f.source.deliver(.gesture(gFree))
        await settle()

        // Requires confirmation because .back already exists
        #expect(f.model.pendingDuplicate != nil)
        #expect(f.model.pendingDuplicate?.target == .newBinding)
        #expect(f.settings.globalBindingOverrides[gFree] == nil)

        f.model.confirmDuplicate()
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.settings.globalBindingOverrides[gFree] == .bound(.builtIn(.back)))

        let addedRow = f.model.rows.first { $0.gesture == gFree }
        #expect(addedRow?.state == .added)
        #expect(addedRow?.caption == "hinzugefügt")

        // Removing added row drops it completely
        f.model.removeBinding(for: gFree)
        #expect(f.model.rows.first { $0.gesture == gFree } == nil)
    }

    @Test func resetAllClearsDiffAndHasChangesIsFalse() {
        let f = makeFixture()
        f.model.setAction(.builtIn(.forward), for: Gesture(.left))
        f.model.confirmDuplicate()
        #expect(f.model.hasChanges)

        f.model.resetAll()
        #expect(!f.model.hasChanges)
        #expect(f.model.rows.allSatisfy { $0.state == .standard })
    }

    @Test func choiceGroupsStructureAndUserShortcutsPresence() {
        let fNoShortcuts = makeFixture()
        let groupsNoShortcuts = fNoShortcuts.model.choiceGroups
        #expect(groupsNoShortcuts.map(\.title) == [
            GlobalBindingsSettingsModel.groupActions,
            GlobalBindingsSettingsModel.groupAppMenu,
            GlobalBindingsSettingsModel.groupSystem
        ])

        let keys = KeyCombination(key: "t", modifiers: [.command])!
        let shortcut = UserShortcut(id: "sc-tab", title: "Neuer Tab", keys: keys)!
        let fWithShortcuts = makeFixture(userShortcuts: [shortcut])
        let groupsWithShortcuts = fWithShortcuts.model.choiceGroups
        #expect(groupsWithShortcuts.map(\.title) == [
            GlobalBindingsSettingsModel.groupActions,
            GlobalBindingsSettingsModel.groupAppMenu,
            GlobalBindingsSettingsModel.groupSystem,
            GlobalBindingsSettingsModel.groupUserShortcuts
        ])
        let shortcutGroup = groupsWithShortcuts.last
        #expect(shortcutGroup?.choices.first?.reference == .userShortcut(id: "sc-tab"))
        #expect(shortcutGroup?.choices.first?.title == "Neuer Tab")
    }

    @Test func missingUserShortcutInOverrideShowsMissingShortcutState() {
        let f = makeFixture()
        let gLeft = Gesture(.left)
        // Directly inject into settings storage to simulate a dangling ID on a default gesture:
        let danglingOverrides = [gLeft: BindingOverride.bound(.userShortcut(id: "missing-id"))]
        f.storage.data = try! GestoSettings(globalBindingOverrides: danglingOverrides).encodedData()
        let model = GlobalBindingsSettingsModel(
            settings: SettingsModel(store: SettingsStore(storage: f.storage)),
            defaults: .globalDefaults,
            capture: f.controller
        )

        let row = model.rows.first { $0.gesture == gLeft }
        #expect(row?.state == .missingShortcut)
        #expect(row?.canResetToDefault == true)
        #expect(row?.actionTitle == ActionPresentation.missingShortcutTitle)
        #expect(row?.caption == GlobalBindingsSettingsModel.missingShortcutCaption)
    }

    @Test func persistenceAcrossNewSettingsModelInstance() {
        let f = makeFixture()
        f.model.setAction(.builtIn(.undo), for: Gesture(.left))
        f.model.confirmDuplicate()

        let newStore = SettingsStore(storage: f.storage)
        let newModel = SettingsModel(store: newStore)
        let newBindingsModel = GlobalBindingsSettingsModel(settings: newModel, defaults: .globalDefaults, capture: f.controller)
        let row = newBindingsModel.rows.first { $0.gesture == Gesture(.left) }
        #expect(row?.state == .changed)
        #expect(row?.reference == .builtIn(.undo))
    }

    @Test func recordingGuardsIgnoreEditsAndToggleClearsPendingDuplicate() async {
        let f = makeFixture()
        // Trigger pending duplicate first
        f.model.setAction(.builtIn(.forward), for: Gesture(.left))
        #expect(f.model.pendingDuplicate != nil)

        // Starting recording clears pendingDuplicate
        f.model.toggleRecording()
        #expect(f.model.isRecording)
        #expect(f.model.pendingDuplicate == nil)

        // Edits while recording are ignored
        f.model.setAction(.system(.volumeUp), for: Gesture(.left))
        f.model.removeBinding(for: Gesture(.left))
        f.model.resetBinding(for: Gesture(.left))
        f.model.resetAll()
        #expect(f.settings.globalBindingOverrides.isEmpty)

        f.model.cancelRecording()
    }

    @Test func cancelDuplicateOnNewBindingLeavesBindingsUnchanged() async {
        let f = makeFixture()
        f.model.newBindingAction = .builtIn(.undo)
        f.model.toggleRecording()
        let gNew = Gesture(.right, .down, .right)
        f.source.deliver(.gesture(gNew))
        await settle()

        #expect(f.model.pendingDuplicate?.target == .newBinding)
        f.model.cancelDuplicate()
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.settings.globalBindingOverrides[gNew] == nil)
    }

    // MARK: - Activate App

    @Test func pickAppBindsActivateApp() {
        let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        let picker = FakeApplicationPicker(result: .picked(safari))
        let f = makeFixture(appPicker: picker)
        let gesture = Gesture(.left)
        f.model.pickAppToActivate(for: gesture)
        #expect(picker.requests == 1)
        #expect(f.settings.globalBindingOverrides[gesture] == .bound(.activateApp(safari)))
        #expect(f.model.rows.first { $0.gesture == gesture }?.actionTitle == "App aktivieren: Safari")
    }

    @Test func pickAppCancelledChangesNothing() {
        let picker = FakeApplicationPicker(result: .cancelled)
        let f = makeFixture(appPicker: picker)
        f.model.pickAppToActivate(for: Gesture(.left))
        #expect(f.settings.globalBindingOverrides.isEmpty)
        #expect(f.model.hint == nil)
    }

    @Test func pickAppInvalidShowsHint() {
        let picker = FakeApplicationPicker(result: .invalid)
        let f = makeFixture(appPicker: picker)
        let gesture = Gesture(.left)
        f.model.pickAppToActivate(for: gesture)
        #expect(f.settings.globalBindingOverrides.isEmpty)
        #expect(f.model.hint == .init(
            target: .row(gesture),
            text: AppMenuSettingsModel.invalidAppMessage,
            isError: true
        ))
    }

    @Test func pickFinderOnDefaultRowKeepsNoOverride() {
        let picker = FakeApplicationPicker(result: .picked(.finder))
        let f = makeFixture(appPicker: picker)
        let gesture = Gesture(.left, .right, .up)
        f.model.pickAppToActivate(for: gesture)
        #expect(f.settings.globalBindingOverrides[gesture] == nil)
    }

    @Test func pickSameAppOnSecondGestureAsksDuplicate() {
        let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        let picker = FakeApplicationPicker(result: .picked(safari))
        let f = makeFixture(appPicker: picker)
        f.model.pickAppToActivate(for: Gesture(.left))
        f.model.pickAppToActivate(for: Gesture(.right))
        #expect(f.model.pendingDuplicate?.reference == .activateApp(safari))
        #expect(f.model.pendingDuplicate?.otherGestures == [Gesture(.left)])
    }

    @Test func pickAppIgnoredWhileRecording() {
        let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        let picker = FakeApplicationPicker(result: .picked(safari))
        let f = makeFixture(appPicker: picker)
        f.model.toggleRecording()
        f.model.pickAppToActivate(for: Gesture(.left))
        #expect(picker.requests == 0)
        #expect(f.settings.globalBindingOverrides.isEmpty)
        f.model.cancelRecording()
    }

    @Test func pickAppIgnoredWhenRecordingStartsWhilePickerIsOpen() {
        let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        let picker = FakeApplicationPicker(result: .picked(safari))
        picker.defersCompletion = true
        let f = makeFixture(appPicker: picker)
        f.model.pickAppToActivate(for: Gesture(.left))
        f.model.toggleRecording()
        picker.finish()
        #expect(f.settings.globalBindingOverrides.isEmpty)
        f.model.cancelRecording()
    }

    @Test func pickAppForNewBindingSetsActionAndTitle() {
        let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        let picker = FakeApplicationPicker(result: .picked(safari))
        let f = makeFixture(appPicker: picker)
        f.model.pickAppForNewBinding()
        #expect(f.model.newBindingAction == .activateApp(safari))
        #expect(f.model.newBindingTitle == "App aktivieren: Safari")
    }

    @Test func pickSameAppWithDifferentCasingAsksDuplicate() {
        let safariUpper = LauncherApp(bundleIdentifier: "COM.APPLE.SAFARI", name: "Safari Browser")!
        let safariLower = LauncherApp(bundleIdentifier: "com.apple.safari", name: "Safari")!
        let picker = FakeApplicationPicker(result: .picked(safariUpper))
        let f = makeFixture(appPicker: picker)
        f.model.pickAppToActivate(for: Gesture(.left))
        picker.result = .picked(safariLower)
        f.model.pickAppToActivate(for: Gesture(.right))
        #expect(f.model.pendingDuplicate?.otherGestures == [Gesture(.left)])
    }
}

@MainActor
@Suite("Global choice groups")
struct GlobalChoiceGroupsTests {
    private func makeModel(_ shortcuts: [UserShortcut]) -> GlobalBindingsSettingsModel {
        let store = SettingsStore(storage: InMemorySettingsStorage())
        if !shortcuts.isEmpty {
            store.update { $0.userShortcuts = shortcuts }
        }
        let controller = GestureCaptureController()
        controller.attach(FakeGestureCaptureSource())
        return GlobalBindingsSettingsModel(
            settings: SettingsModel(store: store),
            defaults: .globalDefaults,
            capture: controller
        )
    }

    @Test("static choice groups match the model without shortcuts")
    func matchesWithoutShortcuts() {
        let model = makeModel([])
        #expect(GlobalBindingsSettingsModel.choiceGroups(userShortcuts: []) == model.choiceGroups)
    }

    @Test("static choice groups match the model with a shortcut")
    func matchesWithShortcut() throws {
        let keys = try #require(KeyCombination(key: "r", modifiers: [.command]))
        let shortcut = try #require(UserShortcut(id: "reload", title: "Reload", keys: keys))
        let model = makeModel([shortcut])
        #expect(GlobalBindingsSettingsModel.choiceGroups(userShortcuts: [shortcut]) == model.choiceGroups)
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(GlobalBindingsSettingsModel.recordButton == "Record")
            #expect(GlobalBindingsSettingsModel.groupAppMenu == "App Menu")
            #expect(GlobalBindingsSettingsModel.savedHint(gesture: "↓", actionTitle: "Back") == "Saved: ↓ for “Back”.")
            #expect(GlobalBindingsSettingsModel.conflictHint(gesture: "↓", actionTitle: "Back")
                == "↓ is already assigned to “Back”. Nothing was changed.")
            #expect(GlobalBindingsSettingsModel.changedCaption(defaultTitle: "Back") == "changed – default: Back")
        }
    }
}
