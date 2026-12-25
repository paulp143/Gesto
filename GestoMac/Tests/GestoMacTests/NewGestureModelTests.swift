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
        #expect(f.model.gestureMessage?.isError == true)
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
        #expect(f.model.gestureMessage?.isError == true)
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
        #expect(f.model.actionMessage?.isError == true)
        #expect(f.storage.writes == writes)
    }

    @Test func theChoicesContainTheUserShortcuts() throws {
        let keys = try #require(KeyCombination(key: "k", modifiers: .command))
        let f = makeFixture { store in store.update { _ = $0.addUserShortcut(title: "Mine", keys: keys, id: "mine") } }
        #expect(f.model.choiceGroups == GlobalBindingsSettingsModel.choiceGroups(userShortcuts: f.settings.userShortcuts))
    }
}
