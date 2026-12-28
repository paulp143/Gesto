import GestoCore
import Testing

/// The General tab's trigger picker (issue #260): labels, persistence through the settings model and reset.
@MainActor
@Suite("Gesture trigger settings")
struct GestureTriggerSettingsModelTests {
    @Test("every trigger has its own non-empty name and description")
    func namesAndDetailsAreUniqueAndFilled() {
        let names = GestureTrigger.macPresets.map(\.displayName)
        let details = GestureTrigger.macPresets.map(\.detail)
        #expect(names.allSatisfy { !$0.isEmpty })
        #expect(details.allSatisfy { !$0.isEmpty })
        #expect(Set(names).count == GestureTrigger.macPresets.count)
        #expect(Set(details).count == GestureTrigger.macPresets.count)
    }

    @Test("⌃⌥ is a preset with its own description in both languages")
    func controlOptionPresetTexts() {
        #expect(GestureTrigger.macPresets == GestureTrigger.presets + [.controlOptionHold])
        #expect(GestureTrigger.controlOptionHold.displayName == "⌃⌥ halten")
        #expect(GestureTrigger.controlOptionHold.detail.contains("Trackpad"))
        Localization.$override.withValue(.english) {
            #expect(GestureTrigger.controlOptionHold.displayName == "Hold ⌃⌥")
            #expect(GestureTrigger.controlOptionHold.detail.contains("one finger on the trackpad"))
        }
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

    @Test("a side button and a modifier-and-button trigger are named and described")
    func customButtonTexts() throws {
        let side = try #require(GestureTrigger(button: .other(3)))
        #expect(side.displayName == "Maustaste 4 ziehen")
        #expect(side.howTo == "Maustaste 4 halten, ziehen, loslassen.")
        #expect(side.noStrokeHint == "Nur geklickt. Maustaste 4 halten, ziehen, loslassen.")
        #expect(side.detail == "Ein Klick ohne Strich wird nachgespielt.")
        let middle = try #require(GestureTrigger(button: .middle, modifiers: [.command, .option]))
        #expect(middle.displayName == "⌥⌘ + Mittelklick ziehen")
        #expect(middle.howTo == "⌥⌘ halten, mit der Mitteltaste klicken und ziehen, loslassen.")
    }

    @Test("a key trigger and a modifier-only trigger are named and described")
    func keyAndModifierTexts() throws {
        let key = GestureTrigger(key: try #require(TriggerKey(code: 105, label: "F13")))
        #expect(key.displayName == "F13 halten")
        #expect(key.howTo == "F13 halten, die Maus bewegen, loslassen.")
        #expect(key.noStrokeHint == "Nicht bewegt. F13 halten, die Maus bewegen, loslassen.")
        let withModifier = GestureTrigger(key: try #require(TriggerKey(code: 105, label: "F13")), modifiers: [.control])
        #expect(withModifier.displayName == "⌃ + F13 halten")
        let modifiers = try #require(GestureTrigger(holding: [.control, .option]))
        #expect(modifiers.displayName == "⌃⌥ halten")
        #expect(modifiers.howTo == "⌃⌥ halten, die Maus bewegen, loslassen.")
    }

    @Test("the right button keeps its guidance and gets the no-stroke hint")
    func rightButtonGuidance() {
        #expect(GestureTrigger.secondaryButtonDrag.howTo
            == "Rechte Maustaste halten, ziehen, loslassen. Auf dem Trackpad: mit zwei Fingern klicken und ziehen.")
        #expect(GestureTrigger.secondaryButtonDrag.noStrokeHint.hasPrefix("Nur geklickt. "))
    }

    @Test("rejections and conflicts have German texts")
    func rejectionAndConflictTexts() {
        #expect(TriggerRejection.plainPrimaryButton.message.contains("Linksklick"))
        #expect(TriggerRejection.unsupportedKey.message == "Diese Taste kann Gesto nicht nachspielen.")
        #expect(TriggerConflict.controlClickIsSecondaryClick.macMessage.hasPrefix("⌃ + Linksklick"))
        #expect(TriggerConflict.singleModifier.macMessage.hasPrefix("Eine einzelne Zusatztaste"))
        #expect(TriggerConflict.windowManagerDrag.macMessage.isEmpty)
    }
}
