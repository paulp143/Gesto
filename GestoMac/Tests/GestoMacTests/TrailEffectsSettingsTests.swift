import GestoCore
import Testing

@MainActor
@Suite("Trail effects settings (issue #306)")
struct TrailEffectsSettingsTests {
    @Test func germanTexts() {
        #expect(TrailEffectsText.advancedTitle == "Erweitert")
        #expect(TrailEffectsText.glowTitle == "Leuchten")
        #expect(TrailEffectsText.arrowTitle == "Pfeil an der Spitze")
        #expect(TrailEffectsText.arrowSizeTitle == "Pfeilgröße")
        #expect(TrailEffectsText.percentText(120) == "120 %")
    }

    @Test func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(TrailEffectsText.advancedTitle == "Advanced")
            #expect(TrailEffectsText.glowTitle == "Glow")
            #expect(TrailEffectsText.arrowTitle == "Arrow at the tip")
            #expect(TrailEffectsText.arrowSizeTitle == "Arrow size")
            #expect(TrailEffectsText.percentText(120) == "120%")
        }
    }

    @Test func resetActionAppearsOnlyWhenChanged() {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(settings.resetAction(for: .trailEffects) == nil)
        settings.trailShowsArrow = false
        let reset = settings.resetAction(for: .trailEffects)
        #expect(reset != nil)
        reset?()
        #expect(settings.trailShowsArrow == true)
    }
}
