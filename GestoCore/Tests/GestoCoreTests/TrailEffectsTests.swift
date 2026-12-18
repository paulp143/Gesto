import Foundation
import Testing
@testable import GestoCore

@Suite("Trail effects (issue #306)")
struct TrailEffectsTests {
    @Test func defaultsAreGlowArrowMedium() {
        #expect(TrailEffects.default == TrailEffects(showsGlow: false, showsArrow: true, arrowScalePercent: 100))
        #expect(GestoSettings.default.trailEffects == .default)
        #expect(TrailEffects.default.arrowScale == 1)
    }

    @Test func arrowScaleIsClamped() {
        #expect(TrailEffects(arrowScalePercent: 20).arrowScalePercent == 50)
        #expect(TrailEffects(arrowScalePercent: 999).arrowScalePercent == 200)

        var effects = TrailEffects.default
        effects.setArrowScalePercent(150)
        #expect(effects.arrowScale == 1.5)
        effects.setArrowScalePercent(-5)
        #expect(effects.arrowScalePercent == 50)
    }

    @Test(arguments: [("20", 50), ("999", 200), ("123.6", 124), ("150", 150), ("1e300", 200)])
    func arrowSizeNumbersDecode(text: String, expected: Int) {
        let settings = GestoSettings.decoded(from: Data(#"{"trailEffects":{"arrowSize":\#(text)}}"#.utf8))
        #expect(settings.trailEffects.arrowScalePercent == expected)
    }

    @Test func defaultSettingsDoNotWriteTheKey() throws {
        let text = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        #expect(!text.contains("\"trailEffects\""))
    }

    @Test func onlyChangedFieldsAreWritten() throws {
        let sizeOnly = String(
            decoding: try GestoSettings(trailEffects: TrailEffects(arrowScalePercent: 150)).encodedData(),
            as: UTF8.self
        )
        #expect(sizeOnly.contains(#""trailEffects":{"arrowSize":150}"#))

        let all = String(
            decoding: try GestoSettings(
                trailEffects: TrailEffects(
                    showsGlow: !TrailEffects.defaultShowsGlow,
                    showsArrow: false,
                    arrowScalePercent: 50
                )
            ).encodedData(),
            as: UTF8.self
        )
        #expect(all.contains(#""trailEffects":{"arrow":false,"arrowSize":50,"glow":\#(!TrailEffects.defaultShowsGlow)}"#))
    }

    @Test func decodesSingleField() {
        let off = GestoSettings.decoded(from: Data(#"{"trailEffects":{"glow":false}}"#.utf8))
        #expect(off.trailEffects == TrailEffects(showsGlow: false))

        let on = GestoSettings.decoded(from: Data(#"{"trailEffects":{"glow":true}}"#.utf8))
        #expect(on.trailEffects == TrailEffects(showsGlow: true))
    }

    @Test(arguments: [#"5"#, #"[]"#, #"null"#, #"{"glow":"x","arrow":1,"arrowSize":"huge"}"#])
    func invalidValuesTakeDefaults(json: String) {
        let settings = GestoSettings.decoded(from: Data(#"{"trailEffects":\#(json)}"#.utf8))
        #expect(settings.trailEffects == .default)
    }

    @Test func validFieldsSurviveInvalidNeighbours() {
        let settings = GestoSettings.decoded(from: Data(#"{"trailEffects":{"glow":true,"arrow":"x","arrowSize":150}}"#.utf8))
        #expect(settings.trailEffects == TrailEffects(showsGlow: true, showsArrow: TrailEffects.defaultShowsArrow, arrowScalePercent: 150))
    }

    @Test func missingKeyTakesDefault() {
        #expect(GestoSettings.decoded(from: Data("{}".utf8)).trailEffects == .default)
    }

    @Test func roundTrip() throws {
        let settings = GestoSettings(
            trailEffects: TrailEffects(showsGlow: false, showsArrow: true, arrowScalePercent: 170)
        )
        let decoded = GestoSettings.decoded(from: try settings.encodedData())
        #expect(decoded == settings)
    }
}
