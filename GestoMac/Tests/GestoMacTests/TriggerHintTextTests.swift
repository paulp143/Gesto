import GestoCore
import Testing

/// Hints of the apps and blocked tabs name the trigger the user chose (issue #279).
@MainActor
@Suite("Trigger hint texts")
struct TriggerHintTextTests {
    @Test func recordingHintNamesTheTrigger() throws {
        let key = GestureTrigger(key: try #require(TriggerKey(code: 105, label: "F13")))
        #expect(GlobalBindingsSettingsModel.recordingHint(for: key)
            == "Zeichne jetzt die Geste: F13 halten, die Maus bewegen, loslassen. Escape bricht ab.")
        #expect(GlobalBindingsSettingsModel.recordingHint(for: .secondaryButtonDrag).hasPrefix(
            "Zeichne jetzt die Geste: Rechte Maustaste halten, ziehen, loslassen."))
    }

    @Test func noGestureHintNamesTheTrigger() throws {
        let side = try #require(GestureTrigger(button: .other(3)))
        #expect(GlobalBindingsSettingsModel.noGestureHint(for: side) == "Keine Geste erkannt. Maustaste 4 halten, ziehen, loslassen.")
    }

    @Test func quitCaptionNoLongerNamesRightClickOnly() {
        #expect(GlobalBindingsSettingsModel.quitConfirmationCaption.contains("ein Klick ohne Strich"))
        #expect(!GlobalBindingsSettingsModel.quitConfirmationCaption.contains("ein Rechtsklick"))
    }

    @Test func blockedTextsUseTheGenericTrigger() {
        #expect(!BlockedSettingsModel.intro.contains("Rechtsklick"))
        #expect(BlockedSettingsModel.intro.contains("Der Auslöser geht dort direkt an die App"))
        #expect(!BlockedSettingsModel.appsFooter.contains("Rechts-Ziehen"))
        #expect(BlockedSettingsModel.appsFooter.contains("erreicht der Auslöser immer die App selbst"))
    }

    @Test("English texts")
    func englishTexts() throws {
        let side = try #require(GestureTrigger(button: .other(3)))
        let key = GestureTrigger(key: try #require(TriggerKey(code: 105, label: "F13")))
        Localization.$override.withValue(.english) {
            #expect(GestureTrigger.secondaryButtonDrag.displayName == "Right-click and drag")
            #expect(GestureTrigger.customChoiceTitle == "Custom Trigger …")
            #expect(key.displayName == "Hold F13")
            #expect(side.noStrokeHint == "Only clicked. Hold mouse button 4, drag, release.")
            #expect(key.noStrokeHint == "Did not move. Hold F13, move the mouse, release.")
            #expect(TriggerRejection.unsupportedKey.message == "Gesto cannot replay this key.")
        }
    }

    @Test func hintsNameTheSecondTriggerOnlyWhenItIsOn() throws {
        let side = try #require(GestureTrigger(button: .other(3)))
        #expect(GlobalBindingsSettingsModel.recordingHint(for: side, second: .controlOptionHold)
            == "Zeichne jetzt die Geste: Maustaste 4 halten, ziehen, loslassen. Oder: ⌃⌥ halten, die Maus bewegen, loslassen. Escape bricht ab.")
        #expect(GlobalBindingsSettingsModel.noGestureHint(for: side, second: .controlOptionHold)
            == "Keine Geste erkannt. Maustaste 4 halten, ziehen, loslassen. Oder: ⌃⌥ halten, die Maus bewegen, loslassen.")
        #expect(GlobalBindingsSettingsModel.refusalHint(
            .noGesture, target: .row(Gesture(.up)), trigger: side, second: .controlOptionHold
        )?.text == GlobalBindingsSettingsModel.noGestureHint(for: side, second: .controlOptionHold))
        #expect(!GlobalBindingsSettingsModel.recordingHint(for: side).contains("Oder"))
        Localization.$override.withValue(.english) {
            #expect(GestureTriggers(side, second: .controlOptionHold).howTo
                == "Hold mouse button 4, drag, release. Or: Hold ⌃⌥, move the mouse, release.")
        }
    }
}
