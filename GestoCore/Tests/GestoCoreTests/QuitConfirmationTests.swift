import Foundation
import Testing
@testable import GestoCore

@Suite("Quit confirmation")
struct QuitConfirmationTests {
    private let quitGesture = Gesture(.up, .down, .up, .left)
    private let confirmation = Gesture(.up, .down, .up, .right)

    private func decode(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    @Test func defaultIsOnWithUpDownUpRight() {
        #expect(QuitConfirmation.default.isEnabled)
        #expect(QuitConfirmation.default.gesture == confirmation)
    }

    @Test func initReplacesEmptyGesture() {
        #expect(QuitConfirmation(gesture: Gesture.empty).gesture == confirmation)
    }

    @Test func missingFieldDecodesToDefault() {
        #expect(decode(#"{}"#).quitConfirmation == .default)
    }

    @Test("null or a non-object takes the default", arguments: ["null", "5", "\"x\""])
    func nullOrNonObjectDecodesToDefault(json: String) {
        #expect(decode(#"{"quitConfirmation":\#(json)}"#).quitConfirmation == .default)
    }

    @Test func invalidFieldsFallBackFieldwise() {
        let invalidFields = decode(#"{"quitConfirmation":{"enabled":"x","gesture":["up","up"]}}"#)
        #expect(invalidFields.quitConfirmation == .default)

        let invalidGesture = decode(#"{"quitConfirmation":{"enabled":false,"gesture":["sideways"]}}"#)
        #expect(invalidGesture.quitConfirmation == QuitConfirmation(isEnabled: false, gesture: confirmation))
    }

    @Test func roundTripsThroughEncodedData() throws {
        let settings = GestoSettings(quitConfirmation: QuitConfirmation(isEnabled: false, gesture: Gesture(.up, .left)))
        let decoded = GestoSettings.decoded(from: try settings.encodedData())
        #expect(decoded.quitConfirmation == settings.quitConfirmation)
    }

    @Test func encodesEnabledAndGestureNames() throws {
        let json = String(decoding: try GestoSettings().encodedData(), as: UTF8.self)
        #expect(json.contains(#""quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]}"#))
    }

    @Test func setGestureRejectsEmpty() {
        var settings = GestoSettings()
        let resultValue = settings.setQuitConfirmationGesture(Gesture.empty, defaults: .globalDefaults)
        #expect(resultValue == .emptyGesture)
    }

    @Test func setGestureRejectsTooLong() {
        var settings = GestoSettings()
        let nine = Gesture([.up, .down, .up, .down, .up, .down, .up, .down, .up])
        let resultValue = settings.setQuitConfirmationGesture(nine, defaults: .globalDefaults)
        #expect(resultValue == .tooManyDirections)
        #expect(settings.quitConfirmation.gesture == confirmation)
    }

    @Test func setGestureRejectsDefaultQuitGesture() {
        var settings = GestoSettings()
        let resultValue = settings.setQuitConfirmationGesture(quitGesture, defaults: .globalDefaults)
        #expect(resultValue == .sameAsQuitGesture(quitGesture))
        #expect(settings.quitConfirmation.gesture == confirmation)
    }

    @Test func setGestureRejectsMovedQuitGesture() {
        var settings = GestoSettings()
        let moved = Gesture(.up, .down, .left, .right)
        let movedValue = settings.moveGlobalBinding(from: quitGesture, to: moved, defaults: .globalDefaults)
        #expect(movedValue)
        let resultValue = settings.setQuitConfirmationGesture(moved, defaults: .globalDefaults)
        #expect(resultValue == .sameAsQuitGesture(moved))
        // The old position no longer quits, so it may now confirm.
        let reaccepted = settings.setQuitConfirmationGesture(quitGesture, defaults: .globalDefaults)
        #expect(reaccepted == nil)
    }

    @Test func setGestureAllowsGestureOfOtherAction() {
        var settings = GestoSettings()
        let resultValue = settings.setQuitConfirmationGesture(Gesture(.up, .left), defaults: .globalDefaults)
        #expect(resultValue == nil)
        #expect(settings.quitConfirmation.gesture == Gesture(.up, .left))
    }

    @Test func setEnabledToggles() {
        var settings = GestoSettings()
        settings.setQuitConfirmationEnabled(false)
        #expect(settings.quitConfirmation.isEnabled == false)
        settings.setQuitConfirmationEnabled(true)
        #expect(settings.quitConfirmation.isEnabled)
    }

    @Test func resetAllGlobalBindingsKeepsQuitConfirmation() {
        let custom = QuitConfirmation(isEnabled: false, gesture: Gesture(.up, .left))
        var settings = GestoSettings(quitConfirmation: custom)
        settings.resetAllGlobalBindings()
        #expect(settings.quitConfirmation == custom)
    }

    @Test func quitGesturesListsEveryGlobalQuitBinding() {
        var settings = GestoSettings()
        #expect(settings.quitGestures(defaults: .globalDefaults) == [quitGesture])
        settings.setGlobalBinding(.builtIn(.quitApp), for: Gesture(.up, .left), defaults: .globalDefaults)
        #expect(Set(settings.quitGestures(defaults: .globalDefaults)) == [quitGesture, Gesture(.up, .left)])
    }

    @Test func setGlobalBindingRefusesQuitAppOnConfirmationGesture() {
        var settings = GestoSettings()
        settings.setGlobalBinding(.builtIn(.quitApp), for: confirmation, defaults: .globalDefaults)
        #expect(settings.globalReference(for: confirmation, defaults: .globalDefaults) == nil)
    }

    @Test func moveGlobalBindingRefusesQuitAppOntoConfirmationGesture() {
        var settings = GestoSettings()
        let moved = settings.moveGlobalBinding(from: quitGesture, to: confirmation, defaults: .globalDefaults)
        #expect(!moved)
        #expect(settings.globalReference(for: quitGesture, defaults: .globalDefaults) == .builtIn(.quitApp))
        #expect(settings.globalReference(for: confirmation, defaults: .globalDefaults) == nil)
    }

    @Test func resetAllGlobalBindingsResolvesQuitConfirmationCollision() {
        var settings = GestoSettings()
        settings.setGlobalBinding(nil, for: quitGesture, defaults: .globalDefaults)
        #expect(settings.setQuitConfirmationGesture(quitGesture, defaults: .globalDefaults) == nil)
        settings.resetAllGlobalBindings()
        #expect(settings.quitConfirmation.gesture == confirmation)
    }

    @Test func decodingCollidingQuitConfirmationResolvesToDefault() {
        let json = #"{"quitConfirmation":{"enabled":true,"gesture":["up","down","up","left"]}}"#
        let decoded = GestoSettings.decoded(from: Data(json.utf8))
        #expect(decoded.quitConfirmation.gesture == confirmation)
    }
}
