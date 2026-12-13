import GestoCore
import Testing

/// The General tab's trigger picker (issue #260): labels, persistence through the settings model and reset.
@MainActor
@Suite("Gesture trigger settings")
struct GestureTriggerSettingsModelTests {
    @Test("every trigger has its own non-empty name and description")
    func namesAndDetailsAreUniqueAndFilled() {
        let names = GestureTrigger.allCases.map(\.displayName)
        let details = GestureTrigger.allCases.map(\.detail)
        #expect(names.allSatisfy { !$0.isEmpty })
        #expect(details.allSatisfy { !$0.isEmpty })
        #expect(Set(names).count == GestureTrigger.allCases.count)
        #expect(Set(details).count == GestureTrigger.allCases.count)
    }

    @Test("the right-button drag keeps its name")
    func rightButtonNameIsUnchanged() {
        #expect(GestureTrigger.secondaryButtonDrag.displayName == "Rechtsklick ziehen")
    }

    @Test("writing the trigger persists and mirrors it")
    func writingPersistsAndMirrors() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        #expect(model.gestureTrigger == .secondaryButtonDrag)

        model.gestureTrigger = .optionPrimaryButtonDrag

        #expect(model.gestureTrigger == .optionPrimaryButtonDrag)
        #expect(GestoSettings.decoded(from: storage.data).gestureTrigger == .optionPrimaryButtonDrag)
    }

    @Test("resetting the trigger restores the right-button drag")
    func resetRestoresDefault() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        model.gestureTrigger = .middleButtonDrag
        #expect(model.isModified(.gestureTrigger))

        model.reset(.gestureTrigger)

        #expect(model.gestureTrigger == .secondaryButtonDrag)
        #expect(!model.isModified(.gestureTrigger))
    }
}
