import Foundation
import GestoCore
import Testing

/// Counts the writes, so a save is provably one.
@MainActor
private final class CountingSettingsStorage: SettingsStorage {
    var data: Data?
    private(set) var writes = 0

    func loadSettingsData() -> Data? { data }

    func saveSettingsData(_ data: Data) {
        self.data = data
        writes += 1
    }
}

@MainActor
@Suite("New gesture model")
struct NewGestureModelTests {
    @MainActor
    private struct Fixture {
        let storage: CountingSettingsStorage
        let settings: SettingsModel
        let picker: FakeApplicationPicker
        let model: NewGestureModel

        func reference(_ gesture: GestoGesture) -> ActionReference? {
            settings.settings.globalReference(for: gesture, defaults: .globalDefaults)
        }
    }

    private let free = Gesture(.up)
    private let back = Gesture(.left)
    private let mail = LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail")!

    private func makeFixture(
        picker: FakeApplicationPicker = FakeApplicationPicker(),
        prepare: (SettingsStore) -> Void = { _ in }
    ) -> Fixture {
        let storage = CountingSettingsStorage()
        let store = SettingsStore(storage: storage)
        prepare(store)
        let settings = SettingsModel(store: store)
        let model = NewGestureModel(scope: .global, settings: settings, defaults: .globalDefaults, appPicker: picker)
        return Fixture(storage: storage, settings: settings, picker: picker, model: model)
    }

    /// Draws `gesture` into the field, 80 points per direction.
    private func draw(_ gesture: GestoGesture, into model: NewGestureModel) {
        var x = 100.0
        var y = 100.0
        model.draw(.began, x: x, y: y)
        for direction in gesture.directions {
            switch direction {
            case .up: y -= 80
            case .down: y += 80
            case .left: x -= 80
            case .right: x += 80
            }
            model.draw(.moved, x: x, y: y)
        }
        model.draw(.ended, x: x, y: y)
    }

    // MARK: Creating

    @Test func aDrawnGestureThenAnActionIsStoredInOneWrite() {
        let f = makeFixture()
        draw(free, into: f.model)
        #expect(f.model.gesture == free)
        f.model.choose(.system(.missionControl))
        #expect(f.model.actionTitle == ActionPresentation.title(for: SystemFunction.missionControl))
        let writes = f.storage.writes
        #expect(f.model.canSave)
        #expect(f.model.save())
        #expect(f.reference(free) == .system(.missionControl))
        #expect(f.storage.writes == writes + 1)
    }

    @Test func anActionThenArrowButtonsIsStored() {
        let f = makeFixture()
        f.model.choose(.builtIn(.copy))
        f.model.append(.up)
        f.model.append(.up)
        f.model.append(.left)
        f.model.append(.down)
        f.model.removeLast()
        #expect(f.model.gesture == Gesture(.up, .left))
        f.model.removeLast()
        #expect(f.model.save())
        #expect(f.reference(free) == .builtIn(.copy))
    }

    @Test func anAppPickedInTheDialogIsStored() {
        let f = makeFixture(picker: FakeApplicationPicker(result: .picked(mail)))
        f.model.append(.up)
        f.model.pickApp()
        #expect(f.model.actionTitle == ActionPresentation.activateAppTitle(mail))
        #expect(f.model.save())
        #expect(f.reference(free) == .activateApp(mail))
    }

    @Test func anInvalidAppShowsAMessageAndKeepsTheAction() {
        let f = makeFixture(picker: FakeApplicationPicker(result: .invalid))
        f.model.choose(.builtIn(.copy))
        f.model.pickApp()
        #expect(f.model.actionMessage == .init(text: AppMenuSettingsModel.invalidAppMessage, isError: true))
        #expect(f.model.action == .existing(.builtIn(.copy)))
        f.model.choose(.builtIn(.paste))
        #expect(f.model.actionMessage == nil)
    }

    @Test func aLateAppAnswerDoesNotReplaceANewerChoice() {
        let picker = FakeApplicationPicker(result: .picked(mail))
        picker.defersCompletion = true
        let f = makeFixture(picker: picker)
        f.model.pickApp()
        f.model.choose(.builtIn(.copy))
        picker.finish()
        #expect(f.model.action == .existing(.builtIn(.copy)))
    }

    @Test func anAppAnswerAfterTheEndIsIgnored() {
        let picker = FakeApplicationPicker(result: .picked(mail))
        picker.defersCompletion = true
        let f = makeFixture(picker: picker)
        f.model.pickApp()
        f.model.end()
        f.model.end()
        picker.finish()
        #expect(f.model.action == nil)
    }

    @Test func savingNeedsAGestureAndAnAction() {
        let f = makeFixture()
        #expect(!f.model.canSave)
        f.model.choose(.builtIn(.copy))
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        f.model.removeLast()
        let other = makeFixture()
        other.model.append(.up)
        #expect(!other.model.canSave)
        #expect(!other.model.save())
        #expect(f.storage.writes == 0)
        #expect(other.storage.writes == 0)
    }

    @Test func endingWithoutSavingChangesNothing() {
        let f = makeFixture()
        draw(back, into: f.model)
        f.model.choose(.builtIn(.copy))
        f.model.isReplacing = true
        f.model.end()
        #expect(f.storage.writes == 0)
        #expect(f.reference(back) == .builtIn(.back))
    }

    // MARK: Drawing

    @Test func theRunningStrokeShowsItsDirections() {
        let f = makeFixture()
        f.model.append(.up)
        f.model.draw(.began, x: 0, y: 0)
        #expect(f.model.displayedGesture == free)
        f.model.draw(.moved, x: 80, y: 0)
        #expect(f.model.displayedGesture == Gesture(.right))
        #expect(f.model.gesture == free)
        f.model.draw(.cancelled, x: 80, y: 0)
        #expect(f.model.displayedGesture == free)
        #expect(f.model.gesture == free)
    }

    @Test func anUnrecognizedStrokeShowsAHintAndKeepsTheGesture() {
        let f = makeFixture()
        f.model.append(.up)
        f.model.draw(.began, x: 10, y: 10)
        f.model.draw(.ended, x: 11, y: 10)
        #expect(f.model.gesture == free)
        #expect(f.model.gestureMessage == .init(text: NewGestureModel.notRecognizedMessage, isError: true))
        f.model.append(.left)
        #expect(f.model.gestureMessage == nil)
    }

    // MARK: Conflicts

    @Test func anOccupiedGestureIsReplacedOnlyAfterAgreeingAndOnlyWhenSaving() throws {
        let f = makeFixture()
        draw(back, into: f.model)
        let conflict = try #require(f.model.conflict)
        #expect(conflict.reference == .builtIn(.back))
        #expect(conflict.title == ActionPresentation.title(for: GestureAction.back))
        f.model.choose(.builtIn(.copy))
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        f.model.isReplacing = true
        #expect(f.model.canSave)
        #expect(f.storage.writes == 0)
        #expect(f.model.save())
        #expect(f.reference(back) == .builtIn(.copy))
    }

    @Test func everyNewGestureInputDropsTheConsent() {
        let f = makeFixture()
        f.model.choose(.builtIn(.copy))
        draw(back, into: f.model)
        f.model.isReplacing = true
        draw(back, into: f.model)
        #expect(!f.model.isReplacing)
        f.model.isReplacing = true
        f.model.append(.left)
        #expect(!f.model.isReplacing)
        f.model.isReplacing = true
        f.model.removeLast()
        f.model.append(.left)
        #expect(!f.model.isReplacing)
    }

    @Test func anUnrecognizedStrokeKeepsTheConsent() {
        let f = makeFixture()
        f.model.choose(.builtIn(.copy))
        draw(back, into: f.model)
        f.model.isReplacing = true
        f.model.draw(.began, x: 10, y: 10)
        f.model.draw(.ended, x: 10, y: 10)
        #expect(f.model.isReplacing)
        f.model.isReplacing = false
        #expect(!f.model.canSave)
    }

    @Test func consentDoesNotCoverABindingThatChangedMeanwhile() {
        let f = makeFixture()
        draw(back, into: f.model)
        f.model.choose(.builtIn(.copy))
        f.model.isReplacing = true
        f.settings.setGlobalBinding(.builtIn(.paste), for: back, defaults: .globalDefaults)
        let writes = f.storage.writes
        #expect(!f.model.isReplacing)
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        #expect(f.reference(back) == .builtIn(.paste))
        #expect(f.storage.writes == writes)
        #expect(f.model.gestureMessage == .init(text: NewGestureModel.changedMeanwhileMessage, isError: true))
    }

    @Test func aGestureOccupiedMeanwhileBlocksSaving() {
        let f = makeFixture()
        f.model.append(.up)
        f.model.choose(.builtIn(.copy))
        #expect(f.model.canSave)
        f.settings.setGlobalBinding(.builtIn(.paste), for: free, defaults: .globalDefaults)
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        #expect(f.reference(free) == .builtIn(.paste))
    }

    @Test func anUnknownShortcutOnTheGestureIsStillAConflict() throws {
        let keys = try #require(KeyCombination(key: "k", modifiers: .command))
        let f = makeFixture { store in
            store.update {
                _ = $0.addUserShortcut(title: "Gone", keys: keys, id: "gone")
                $0.setGlobalBinding(.userShortcut(id: "gone"), for: Gesture(.up), defaults: .globalDefaults)
                $0.userShortcuts = []
            }
        }
        f.model.append(.up)
        f.model.choose(.builtIn(.copy))
        #expect(f.model.conflict?.title == ActionPresentation.missingShortcutTitle)
        f.model.isReplacing = true
        #expect(f.model.save())
        #expect(f.reference(free) == .builtIn(.copy))
    }

    @Test func theActionThatIsAlreadyOnTheGestureIsNoConflictAndIsSwitchedOn() {
        let f = makeFixture { store in store.update { $0.setAction(.back, enabled: false) } }
        draw(back, into: f.model)
        f.model.choose(.builtIn(.back))
        #expect(f.model.conflict == nil)
        #expect(f.model.notes == [NewGestureModel.actionOffNote])
        #expect(f.model.save())
        #expect(f.settings.isActionEnabled(.back))
        #expect(f.reference(back) == .builtIn(.back))
    }

    // MARK: Confirmation gesture

    @Test func theConfirmationGestureIsLockedForEveryActionWhileConfirmationIsOn() {
        let f = makeFixture()
        let confirmation = QuitConfirmation.defaultGesture
        draw(confirmation, into: f.model)
        #expect(f.model.lockedMessage != nil)
        f.model.choose(.builtIn(.copy))
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        #expect(f.storage.writes == 0)
    }

    @Test func withConfirmationOffOnlyQuitAppIsLocked() {
        let f = makeFixture { store in store.update { $0.setQuitConfirmationEnabled(false) } }
        draw(QuitConfirmation.defaultGesture, into: f.model)
        f.model.choose(.builtIn(.quitApp))
        #expect(f.model.lockedMessage != nil)
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        f.model.choose(.builtIn(.copy))
        #expect(f.model.lockedMessage == nil)
        #expect(f.model.save())
    }

    // MARK: Notes

    @Test func anActionOnOtherGesturesAndSwitchedOffIsAnnounced() {
        let f = makeFixture { store in store.update { $0.setAction(.back, enabled: false) } }
        f.model.append(.up)
        f.model.choose(.builtIn(.back))
        #expect(f.model.notes == [
            NewGestureModel.otherGesturesNote(title: ActionPresentation.title(for: GestureAction.back), gestures: "←"),
            NewGestureModel.actionOffNote,
        ])
        #expect(f.model.canSave)
    }

    @Test func aShortcutDeletedMeanwhileCannotBeSaved() throws {
        let keys = try #require(KeyCombination(key: "k", modifiers: .command))
        let f = makeFixture { store in store.update { _ = $0.addUserShortcut(title: "Mine", keys: keys, id: "mine") } }
        f.model.append(.up)
        f.model.choose(.userShortcut(id: "mine"))
        #expect(f.model.canSave)
        f.settings.removeUserShortcut(id: "mine", bundledBundleIdentifiers: [])
        let writes = f.storage.writes
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        #expect(f.model.actionMessage == .init(text: NewGestureModel.actionMissingMessage, isError: true))
        #expect(f.storage.writes == writes)
    }

    @Test func theChoicesContainTheUserShortcuts() throws {
        let keys = try #require(KeyCombination(key: "k", modifiers: .command))
        let f = makeFixture { store in store.update { _ = $0.addUserShortcut(title: "Mine", keys: keys, id: "mine") } }
        #expect(f.model.choiceGroups == GlobalBindingsSettingsModel.choiceGroups(userShortcuts: f.settings.userShortcuts))
    }

    @Test func savingIsBlockedFromTheStartOfAStrokeUntilItEnds() {
        let f = makeFixture()
        f.model.append(.up)
        f.model.choose(.builtIn(.copy))
        for end in [GestureDrawing.Phase.ended, .cancelled] {
            f.model.draw(.began, x: 10, y: 10)
            #expect(!f.model.canSave)
            #expect(!f.model.save())
            f.model.draw(end, x: 10, y: 10)
            #expect(f.model.canSave)
        }
        #expect(f.storage.writes == 0)
    }

    @Test func theLockedTextSaysWhatIsLocked() {
        let on = makeFixture()
        draw(QuitConfirmation.defaultGesture, into: on.model)
        #expect(on.model.lockedMessage == "↑↓↑→ bestätigt „App beenden“ und lässt sich hier nicht belegen.")
        let off = makeFixture { store in store.update { $0.setQuitConfirmationEnabled(false) } }
        draw(QuitConfirmation.defaultGesture, into: off.model)
        off.model.choose(.builtIn(.quitApp))
        #expect(off.model.lockedMessage
            == "„App beenden“ lässt sich nicht auf ↑↓↑→ legen. Diese Geste ist für die Bestätigung reserviert.")
    }

    @Test func theDrawingHintShowsOnlyWithoutGestureAndStroke() {
        let f = makeFixture()
        #expect(f.model.showsDrawingHint)
        f.model.draw(.began, x: 10, y: 10)
        #expect(!f.model.showsDrawingHint)
        f.model.draw(.cancelled, x: 10, y: 10)
        #expect(f.model.showsDrawingHint)
        f.model.append(.up)
        #expect(!f.model.showsDrawingHint)
        f.model.removeLast()
        #expect(f.model.showsDrawingHint)
    }

    @Test func anOverflowingStrokeKeepsTheGestureAndTheConsent() {
        let f = makeFixture()
        f.model.choose(.builtIn(.copy))
        draw(back, into: f.model)
        f.model.isReplacing = true
        let directions: [Direction] = (0..<10).map { $0.isMultiple(of: 2) ? .right : .down }
        draw(Gesture(directions), into: f.model)
        #expect(f.model.gesture == back)
        #expect(f.model.isReplacing)
        #expect(f.model.gestureMessage == .init(text: GlobalBindingsSettingsModel.tooManyHint, isError: true))
    }

    @Test func endingInTheMiddleOfAStrokeDropsItAndChangesNothing() {
        let f = makeFixture()
        f.model.append(.up)
        f.model.draw(.began, x: 10, y: 10)
        f.model.draw(.moved, x: 90, y: 10)
        f.model.end()
        #expect(f.model.displayedGesture == free)
        f.model.draw(.ended, x: 90, y: 10)
        #expect(f.model.gesture == free)
        #expect(f.storage.writes == 0)
    }

    @Test func aConfirmationGestureMovedOntoTheDrawnGestureLocksIt() {
        let f = makeFixture()
        f.model.append(.up)
        f.model.choose(.builtIn(.copy))
        #expect(f.model.canSave)
        #expect(f.settings.setQuitConfirmationGesture(free, defaults: .globalDefaults) == nil)
        let writes = f.storage.writes
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        #expect(f.model.lockedMessage == NewGestureModel.lockedText(gesture: "↑"))
        #expect(f.storage.writes == writes)
        #expect(f.reference(free) == nil)
    }
}

/// Recording a shortcut inside the dialog.
@MainActor
@Suite("New gesture model with a recorded shortcut")
struct NewGestureRecordingModelTests {
    @MainActor
    private struct Fixture {
        let settings: SettingsModel
        let storage: CountingSettingsStorage
        let keys: FakeShortcutKeyDriver
        let model: NewGestureModel

        var shortcuts: [UserShortcut] { settings.userShortcuts }

        func reference(_ gesture: GestoGesture) -> ActionReference? {
            settings.settings.globalReference(for: gesture, defaults: .globalDefaults)
        }

        /// Records ⌘K.
        func record() {
            model.toggleRecording()
            keys.send(.key(character: "k", modifiers: .command))
        }
    }

    private let free = Gesture(.up)
    private let commandK = KeyCombination(key: "k", modifiers: .command)!

    private func makeFixture(
        picker: FakeApplicationPicker = FakeApplicationPicker(),
        prepare: (SettingsStore) -> Void = { _ in }
    ) -> Fixture {
        let storage = CountingSettingsStorage()
        let store = SettingsStore(storage: storage)
        prepare(store)
        let settings = SettingsModel(store: store)
        let keys = FakeShortcutKeyDriver()
        var ids = 0
        let model = NewGestureModel(
            scope: .global, settings: settings, defaults: .globalDefaults, appPicker: picker, driver: keys.driver,
            makeID: {
                ids += 1
                return "new\(ids)"
            }
        )
        return Fixture(settings: settings, storage: storage, keys: keys, model: model)
    }

    private func existing(_ title: String, id: String = "old") -> (SettingsStore) -> Void {
        let keys = commandK
        return { store in store.update { _ = $0.addUserShortcut(title: title, keys: keys, id: id) } }
    }

    @Test func anEmptyNameTakesTheKeysAsName() {
        let f = makeFixture()
        f.record()
        #expect(!f.keys.isInstalled)
        #expect(f.model.recordedKeysText == "⌘K")
        #expect(f.model.suggestedTitle == "⌘K")
        #expect(f.model.shortcutTitle.isEmpty)
        #expect(f.model.actionMessage == nil)
        #expect(!f.model.canSave)
        f.model.append(.up)
        #expect(f.model.save())
        #expect(f.shortcuts == [UserShortcut(id: "new1", title: "⌘K", keys: commandK)!])
        #expect(f.reference(free) == .userShortcut(id: "new1"))
    }

    @Test func theGestureMayComeFirstAndTheNameIsUsed() {
        let f = makeFixture()
        f.model.append(.up)
        f.record()
        f.model.shortcutTitle = "  Run  "
        #expect(f.model.save())
        #expect(f.shortcuts.map(\.title) == ["Run"])
        #expect(f.reference(free) == .userShortcut(id: "new1"))
    }

    @Test func whitespaceCountsAsEmpty() {
        let f = makeFixture()
        f.model.append(.up)
        f.record()
        f.model.shortcutTitle = "   "
        #expect(f.model.nameMessage == nil)
        #expect(f.model.save())
        #expect(f.shortcuts.map(\.title) == ["⌘K"])
    }

    @Test func aNameWithControlCharactersIsRefused() {
        let f = makeFixture()
        f.model.append(.up)
        f.record()
        f.model.shortcutTitle = "a\u{7}b"
        #expect(f.model.nameMessage == .init(text: NewGestureModel.invalidNameMessage, isError: true))
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        #expect(f.shortcuts.isEmpty)
        #expect(f.reference(free) == nil)
    }

    @Test(arguments: ["", "Mine", " Mine "])
    func theSameKeysReuseTheExistingShortcut(name: String) {
        let f = makeFixture(prepare: existing("Mine"))
        f.model.append(.up)
        f.record()
        f.model.shortcutTitle = name
        #expect(f.model.suggestedTitle == "Mine")
        #expect(f.model.notes == [NewGestureModel.reusedNote(title: "Mine")])
        #expect(f.model.save())
        #expect(f.shortcuts.map(\.id) == ["old"])
        #expect(f.reference(free) == .userShortcut(id: "old"))
    }

    @Test func anotherNameForTheSameKeysAddsASecondShortcut() {
        let f = makeFixture(prepare: existing("Mine"))
        f.model.append(.up)
        f.record()
        f.model.shortcutTitle = "Other"
        #expect(f.model.notes.isEmpty)
        #expect(f.model.save())
        #expect(f.shortcuts.map(\.title) == ["Mine", "Other"])
        #expect(f.reference(free) == .userShortcut(id: "new1"))
    }

    @Test func theReusedShortcutOnItsOwnGestureIsNoConflict() {
        let keys = commandK
        let f = makeFixture { store in
            store.update {
                _ = $0.addUserShortcut(title: "Mine", keys: keys, id: "old")
                $0.setGlobalBinding(.userShortcut(id: "old"), for: Gesture(.up), defaults: .globalDefaults)
            }
        }
        f.model.append(.up)
        f.record()
        #expect(f.model.conflict == nil)
        #expect(f.model.canSave)
    }

    @Test func aRejectedKeyShowsItsHintAndKeepsRecording() {
        let f = makeFixture()
        f.model.append(.up)
        f.model.toggleRecording()
        #expect(f.model.actionMessage == .init(text: UserShortcutsSettingsModel.recordingPrompt, isError: false))
        f.keys.send(.key(character: "k", modifiers: []))
        #expect(f.model.actionMessage == .init(text: UserShortcutsSettingsModel.missingModifierHint, isError: true))
        #expect(f.model.isRecording)
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        f.model.toggleRecording()
        #expect(!f.model.isRecording)
        #expect(f.model.actionMessage == nil)
    }

    @Test func escapeKeepsTheActionChosenBefore() {
        let f = makeFixture()
        f.model.choose(.builtIn(.copy))
        f.model.toggleRecording()
        f.keys.send(.escape)
        #expect(!f.model.isRecording)
        #expect(f.model.action == .existing(.builtIn(.copy)))
        #expect(f.model.actionMessage == nil)
    }

    @Test func aChoiceAfterRecordingWinsAndDropsTheName() {
        let f = makeFixture()
        f.record()
        f.model.shortcutTitle = "Run"
        f.model.choose(.builtIn(.copy))
        #expect(f.model.action == .existing(.builtIn(.copy)))
        #expect(f.model.shortcutTitle.isEmpty)
        #expect(f.model.recordedKeysText == nil)
        f.model.toggleRecording()
        f.model.choose(.builtIn(.paste))
        #expect(!f.model.isRecording)
        #expect(!f.keys.isInstalled)
    }

    @Test func aLateAppAnswerDoesNotReplaceARecordedShortcut() {
        let picker = FakeApplicationPicker(result: .picked(.finder))
        picker.defersCompletion = true
        let f = makeFixture(picker: picker)
        f.model.pickApp()
        f.record()
        picker.finish()
        #expect(f.model.action == .recorded(commandK))
    }

    @Test func aRefusedSaveCreatesNoShortcut() {
        let f = makeFixture()
        f.model.append(.left)
        f.record()
        #expect(f.model.conflict != nil)
        #expect(!f.model.save())
        #expect(f.shortcuts.isEmpty)
        f.model.isReplacing = true
        #expect(f.model.save())
        let added = f.shortcuts.first
        #expect(f.shortcuts.count == 1)
        #expect(f.reference(Gesture(.left)) == added.map { .userShortcut(id: $0.id) })
    }

    @Test func aFailingKeyMonitorIsReported() {
        let f = makeFixture()
        f.keys.failsToInstall = true
        f.model.toggleRecording()
        #expect(!f.model.isRecording)
        #expect(f.model.actionMessage == .init(text: UserShortcutsSettingsModel.recordingUnavailable, isError: true))
    }

    @Test func endingStopsTheRecordingAndReleasesTheModel() {
        let keys = FakeShortcutKeyDriver()
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        var model: NewGestureModel? = NewGestureModel(
            scope: .global, settings: settings, defaults: .globalDefaults,
            appPicker: FakeApplicationPicker(), driver: keys.driver
        )
        weak let released = model
        model?.toggleRecording()
        model?.end()
        #expect(!keys.isInstalled)
        model = nil
        #expect(released == nil)
    }

    @Test(arguments: [true, false])
    func startingARecordingDropsAnOpenAppPanelAnswer(valid: Bool) {
        let picker = FakeApplicationPicker(result: valid ? .picked(.finder) : .invalid)
        picker.defersCompletion = true
        let f = makeFixture(picker: picker)
        f.model.pickApp()
        f.model.toggleRecording()
        picker.finish()
        #expect(f.model.action == nil)
        #expect(f.model.actionMessage == .init(text: UserShortcutsSettingsModel.recordingPrompt, isError: false))
        f.model.end()
    }

    @Test func aNewShortcutAndItsBindingAreOneWriteAndARefusalIsNone() {
        let f = makeFixture()
        f.model.append(.left)
        f.record()
        #expect(!f.model.save())
        #expect(f.storage.writes == 0)
        f.model.isReplacing = true
        #expect(f.model.save())
        #expect(f.storage.writes == 1)
        #expect(f.shortcuts.count == 1)
    }

    @Test func aReusableShortcutDeletedBeforeSavingIsCreatedAnew() {
        let f = makeFixture(prepare: existing("Mine"))
        f.model.append(.up)
        f.record()
        #expect(f.model.suggestedTitle == "Mine")
        f.settings.removeUserShortcut(id: "old", bundledBundleIdentifiers: [])
        #expect(f.model.suggestedTitle == "⌘K")
        #expect(f.model.save())
        #expect(f.shortcuts.map(\.id) == ["new1"])
        #expect(f.reference(free) == .userShortcut(id: "new1"))
    }
}

/// The dialog in an app profile, the user's and a bundled one.
@MainActor
@Suite("New gesture model in app profiles")
struct NewGestureProfileModelTests {
    @MainActor
    private struct Fixture {
        let settings: SettingsModel
        let model: NewGestureModel
    }

    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let free = Gesture(.right, .down, .right)
    private let taken = Gesture(.down, .up)
    private let template = Gesture(.left, .down)

    private var reloadWindow: CustomAction {
        CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.command])!)
    }

    private var base: BundledProfileBase {
        BundledProfileBase(ActionProfile(
            bundleIdentifier: "com.microsoft.VSCode",
            source: "com.microsoft.VSCode.json",
            bindings: ActionBindings([Gesture(.down, .up): .custom(reloadWindow)]),
            templates: ActionBindings([Gesture(.left, .down): .custom(CustomAction(
                title: "Close All Tabs", keys: KeyCombination(key: "w", modifiers: [.command])!
            ))])
        ))
    }

    private var userScope: GestureBindingScope { .userProfile(bundleIdentifier: "com.apple.safari") }
    private var bundledScope: GestureBindingScope { .bundledProfile(base) }

    private func makeFixture(
        _ scope: GestureBindingScope, prepare: (SettingsStore) -> Void = { _ in }
    ) -> Fixture {
        let store = SettingsStore(storage: InMemorySettingsStorage())
        store.update { _ = $0.addAppProfile(safari, reservedBundleIdentifiers: []) }
        prepare(store)
        let settings = SettingsModel(store: store)
        let model = NewGestureModel(
            scope: scope, settings: settings, defaults: .globalDefaults, appPicker: FakeApplicationPicker()
        )
        return Fixture(settings: settings, model: model)
    }

    private func enter(_ gesture: GestoGesture, into model: NewGestureModel) {
        for direction in gesture.directions {
            model.append(direction)
        }
    }

    private func reference(_ gesture: GestoGesture, in f: Fixture, _ scope: GestureBindingScope) -> ActionReference? {
        scope.reference(for: gesture, in: f.settings.settings, defaults: .globalDefaults)
    }

    @Test func aUserProfileStoresTheBindingOnlyForItsApp() {
        let f = makeFixture(userScope)
        enter(free, into: f.model)
        f.model.choose(.builtIn(.copy))
        #expect(f.model.notes.isEmpty)
        #expect(f.model.save())
        #expect(f.settings.settings.appProfileReference(for: free, bundleIdentifier: "com.apple.Safari") == .builtIn(.copy))
        #expect(f.settings.globalBindingOverrides.isEmpty)
    }

    @Test func aGlobalGestureIsNotOccupiedInAProfileAndOnlyAnnounced() {
        for scope in [userScope, bundledScope] {
            let f = makeFixture(scope)
            enter(Gesture(.left), into: f.model)
            let note = AppProfilesSettingsModel.overridesCaption(
                globalTitle: ActionPresentation.title(for: GestureAction.back)
            )
            #expect(f.model.conflict == nil)
            #expect(f.model.notes == [note])
            f.model.choose(.builtIn(.copy))
            #expect(f.model.notes == [note])
            #expect(f.model.save())
            #expect(reference(Gesture(.left), in: f, scope) == .builtIn(.copy))
            #expect(f.settings.globalBindingOverrides.isEmpty)
        }
    }

    @Test func anOccupiedUserProfileGestureIsReplacedAfterAgreeing() {
        let gesture = taken
        let f = makeFixture(userScope) { store in
            store.update {
                _ = $0.setAppProfileBinding(.builtIn(.undo), for: gesture, bundleIdentifier: "com.apple.Safari")
            }
        }
        enter(taken, into: f.model)
        f.model.choose(.builtIn(.redo))
        #expect(f.model.conflict?.reference == .builtIn(.undo))
        #expect(!f.model.save())
        f.model.isReplacing = true
        #expect(f.model.save())
        #expect(reference(taken, in: f, userScope) == .builtIn(.redo))
    }

    @Test func aBundledProfileOffersItsShortcutsAndShowsItsOwnBindingAsOccupied() throws {
        let f = makeFixture(bundledScope)
        #expect(f.model.choiceGroups.first?.choices.map(\.title).contains("Reload Window") == true)
        enter(taken, into: f.model)
        #expect(f.model.conflict?.title == "Reload Window")
        f.model.removeLast()
        f.model.removeLast()
        enter(free, into: f.model)
        f.model.choose(.profileShortcut(title: "Reload Window"))
        #expect(f.model.actionTitle == "Reload Window")
        #expect(f.model.notes == [NewGestureModel.otherGesturesNote(title: "Reload Window", gestures: "↓↑")])
        #expect(f.model.save())
        #expect(reference(free, in: f, bundledScope) == .profileShortcut(title: "Reload Window"))
    }

    @Test func aTemplateAndARemovedDefaultAreFree() {
        let base = base
        let removed = taken
        for (gesture, scope) in [(template, bundledScope), (removed, bundledScope)] {
            let f = makeFixture(scope) { store in
                store.update { _ = $0.setBundledProfileBinding(nil, for: removed, base: base) }
            }
            enter(gesture, into: f.model)
            f.model.choose(.builtIn(.copy))
            #expect(f.model.conflict == nil)
            #expect(f.model.save())
            #expect(reference(gesture, in: f, scope) == .builtIn(.copy))
        }
    }

    @Test func aRecordedShortcutIsStoredInAProfile() {
        for scope in [userScope, bundledScope] {
            let store = SettingsStore(storage: InMemorySettingsStorage())
            store.update { _ = $0.addAppProfile(safari, reservedBundleIdentifiers: []) }
            let settings = SettingsModel(store: store)
            let keys = FakeShortcutKeyDriver()
            let model = NewGestureModel(
                scope: scope, settings: settings, defaults: .globalDefaults,
                appPicker: FakeApplicationPicker(), driver: keys.driver, makeID: { "new" }
            )
            enter(free, into: model)
            model.toggleRecording()
            keys.send(.key(character: "k", modifiers: .command))
            #expect(model.save())
            #expect(scope.reference(for: free, in: settings.settings, defaults: .globalDefaults) == .userShortcut(id: "new"))
        }
    }

    @Test func aSwitchedOffActionIsAnnouncedAndSwitchedOnBySaving() {
        for scope in [userScope, bundledScope] {
            let f = makeFixture(scope) { store in store.update { $0.setAction(.copy, enabled: false) } }
            enter(free, into: f.model)
            f.model.choose(.builtIn(.copy))
            #expect(f.model.notes == [NewGestureModel.actionOffNote])
            #expect(f.model.save())
            #expect(f.settings.isActionEnabled(.copy))
        }
    }

    @Test func theConfirmationGestureIsLockedInProfilesToo() {
        for scope in [userScope, bundledScope] {
            let f = makeFixture(scope)
            enter(QuitConfirmation.defaultGesture, into: f.model)
            f.model.choose(.builtIn(.copy))
            #expect(f.model.lockedMessage != nil)
            #expect(!f.model.save())
        }
    }

    @Test func aProfileThatIsGoneMeanwhileCannotBeSaved() {
        let base = base
        let changes: [(GestureBindingScope, @MainActor (SettingsModel) -> Void)] = [
            (userScope, { $0.removeAppProfile(bundleIdentifier: "com.apple.Safari") }),
            (bundledScope, { $0.setBundledProfileEnabled(false, base: base) }),
        ]
        for (scope, change) in changes {
            let f = makeFixture(scope)
            enter(free, into: f.model)
            f.model.choose(.builtIn(.copy))
            #expect(f.model.canSave)
            change(f.settings)
            let before = f.settings.settings
            #expect(!f.model.canSave)
            #expect(!f.model.save())
            #expect(f.settings.settings == before)
            #expect(f.model.actionMessage == .init(text: NewGestureModel.scopeUnavailableMessage, isError: true))
        }
    }

    @Test func aDeletedBundledProfileCannotBeSaved() {
        let base = base
        let f = makeFixture(bundledScope) { store in store.update { $0.deleteBundledProfile(base) } }
        enter(free, into: f.model)
        f.model.choose(.builtIn(.copy))
        #expect(!f.model.canSave)
        #expect(!f.model.save())
    }

    @Test func anOccupiedBundledGestureIsReplacedOnlyWithConsent() {
        let f = makeFixture(bundledScope)
        enter(taken, into: f.model)
        f.model.choose(.builtIn(.redo))
        let before = f.settings.settings
        #expect(!f.model.canSave)
        #expect(!f.model.save())
        #expect(f.settings.settings == before)
        f.model.isReplacing = true
        #expect(f.model.save())
        #expect(reference(taken, in: f, bundledScope) == .builtIn(.redo))
    }

    private func bind(
        _ reference: ActionReference, to gesture: GestoGesture, in f: Fixture, _ scope: GestureBindingScope
    ) {
        switch scope {
        case .userProfile(let id):
            f.settings.setAppProfileBinding(reference, for: gesture, bundleIdentifier: id)
        case .bundledProfile(let base):
            f.settings.setBundledProfileBinding(reference, for: gesture, base: base)
        case .global:
            f.settings.setGlobalBinding(reference, for: gesture, defaults: .globalDefaults)
        }
    }

    @Test func consentInAProfileDoesNotCoverABindingThatChangedMeanwhile() {
        for scope in [userScope, bundledScope] {
            let f = makeFixture(scope)
            bind(.builtIn(.undo), to: free, in: f, scope)
            enter(free, into: f.model)
            f.model.choose(.builtIn(.copy))
            f.model.isReplacing = true
            #expect(f.model.canSave)
            bind(.builtIn(.paste), to: free, in: f, scope)
            let before = f.settings.settings
            #expect(!f.model.canSave)
            #expect(!f.model.save())
            #expect(f.settings.settings == before)
            #expect(f.model.gestureMessage == .init(text: NewGestureModel.changedMeanwhileMessage, isError: true))
        }
    }

    @Test func aProfileGestureOccupiedMeanwhileIsNotOverwritten() {
        for scope in [userScope, bundledScope] {
            let f = makeFixture(scope)
            enter(free, into: f.model)
            f.model.choose(.builtIn(.copy))
            #expect(f.model.canSave)
            bind(.builtIn(.paste), to: free, in: f, scope)
            let before = f.settings.settings
            #expect(!f.model.canSave)
            #expect(!f.model.save())
            #expect(f.settings.settings == before)
        }
    }

    @Test func anAppPickedInAProfileIsStoredThereAndNotGlobally() {
        for scope in [userScope, bundledScope] {
            let store = SettingsStore(storage: InMemorySettingsStorage())
            store.update { _ = $0.addAppProfile(safari, reservedBundleIdentifiers: []) }
            let settings = SettingsModel(store: store)
            let model = NewGestureModel(
                scope: scope, settings: settings, defaults: .globalDefaults,
                appPicker: FakeApplicationPicker(result: .picked(.finder))
            )
            enter(free, into: model)
            model.pickApp()
            #expect(model.save())
            #expect(scope.reference(for: free, in: settings.settings, defaults: .globalDefaults)
                == .activateApp(.finder))
            #expect(settings.globalBindingOverrides.isEmpty)
        }
    }
}
