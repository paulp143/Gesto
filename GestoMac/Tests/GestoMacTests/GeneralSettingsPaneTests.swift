import Testing

@Suite("General settings pane")
struct GeneralSettingsPaneTests {
    @Test("duration text uses singular for one")
    func durationTextUsesSingularForOne() {
        #expect(GeneralSettingsPane.durationText(seconds: 1) == "Hilfeleiste: 1 Sekunde")
    }

    @Test("duration text uses plural otherwise", arguments: [4, 15])
    func durationTextUsesPluralOtherwise(seconds: Int) {
        #expect(GeneralSettingsPane.durationText(seconds: seconds) == "Hilfeleiste: \(seconds) Sekunden")
    }

    @Test("activation toggle title is German")
    func activationToggleTitleIsGerman() {
        #expect(GeneralSettingsPane.helpBarOnActivationTitle == "Hilfeleiste beim App-Wechsel zeigen")
    }
}
