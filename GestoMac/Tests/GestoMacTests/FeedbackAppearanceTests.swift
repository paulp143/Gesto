import AppKit
import GestoCore
import SwiftUI
import Testing

@Suite("Feedback appearance (issue #177)")
struct FeedbackAppearanceTests {
    private func components(_ color: CGColor) -> [Double] {
        (color.components ?? []).map { Double($0) }
    }

    @Test func appearanceFollowsTheSettings() {
        var settings = GestoSettings(hudPosition: .pointer)
        settings.setTrailWidth(7)
        settings.setTrailColor(.rgb(0xFF8800))
        settings.trailEffects = TrailEffects(showsGlow: false, arrowScalePercent: 150)
        let appearance = FeedbackAppearance(settings)
        #expect(appearance.hudPosition == .pointer)
        #expect(appearance.trailWidth == 7)
        #expect(appearance.trailColor == .rgb(0xFF8800))
        #expect(appearance.trailEffects == TrailEffects(showsGlow: false, arrowScalePercent: 150))
    }

    @Test func defaultAppearanceMatchesDefaultSettings() {
        #expect(FeedbackAppearance.default == FeedbackAppearance(.default))
        #expect(FeedbackAppearance.default.hudPosition == .bottomCenter)
        #expect(FeedbackAppearance.default.trailWidth == 4)
        #expect(FeedbackAppearance.default.trailColor == .accent)
        #expect(FeedbackAppearance.default.trailEffects == .default)
    }

    @Test func changedEffectsGiveADifferentAppearance() {
        var changed = GestoSettings.default
        changed.trailEffects.showsArrow = false
        #expect(FeedbackAppearance(.default) != FeedbackAppearance(changed))
    }

    @Test func equalSettingsGiveEqualAppearances() {
        var changed = GestoSettings.default
        changed.setTrailWidth(9)
        #expect(FeedbackAppearance(.default) == FeedbackAppearance(GestoSettings()))
        #expect(FeedbackAppearance(.default) != FeedbackAppearance(changed))
    }

    @Test func cgColorOfARGBValueHasTheDefaultOpacity() throws {
        let color = try #require(TrailColorConversion.cgColor(.rgb(0xFF0000)))
        let parts = components(color)
        #expect(parts.count == 4)
        #expect(abs(parts[0] - 1) < 1e-6 && abs(parts[1]) < 1e-6 && abs(parts[2]) < 1e-6)
        #expect(abs(parts[3] - TrailStyle.opacity) < 1e-6)
    }

    @Test func cgColorHonoursAnExplicitOpacity() throws {
        let color = try #require(TrailColorConversion.cgColor(.rgb(0x00FF00), opacity: 0.5))
        #expect(abs(components(color)[3] - 0.5) < 1e-6)
    }

    @Test func accentHasNoFixedColor() {
        #expect(TrailColorConversion.cgColor(.accent) == nil)
    }

    @Test func swiftUIColorConvertsToEightBitRGB() {
        #expect(TrailColorConversion.trailColor(from: Color(.sRGB, red: 1, green: 0, blue: 0)) == .rgb(0xFF0000))
        #expect(TrailColorConversion.trailColor(from: Color(.sRGB, red: 0, green: 0, blue: 1)) == .rgb(0x0000FF))
    }

    @Test func colorRoundTripsThroughSwiftUI() {
        for value: UInt32 in [0x3584E4, 0x000000, 0xFFFFFF, 0x123456] {
            let color = TrailColorConversion.color(.rgb(value))
            #expect(TrailColorConversion.trailColor(from: color) == .rgb(value), "\(String(value, radix: 16))")
        }
    }

    @Test func accentMapsToTheSystemAccentColor() {
        #expect(TrailColorConversion.color(.accent) == Color.accentColor)
    }

    @Test func pickingAColorReplacesTheAccentColor() {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        #expect(TrailColorConversion.pickedColor(red, current: .accent) == .rgb(0xFF0000))
        #expect(TrailColorConversion.pickedColor(red, current: .rgb(0x00FF00)) == .rgb(0xFF0000))
    }

    @Test func theAccentColorReportedBackIsNoChoice() throws {
        #expect(TrailColorConversion.pickedColor(.accentColor, current: .accent) == nil)
        // A colour panel reports plain components, possibly in the colour space of the display.
        for space in [NSColorSpace.sRGB, .displayP3, .deviceRGB] {
            let resolved = try #require(NSColor.controlAccentColor.usingColorSpace(space))
            #expect(TrailColorConversion.pickedColor(Color(nsColor: resolved), current: .accent) == nil, "\(space)")
        }
        // Coming from another colour it is one.
        #expect(TrailColorConversion.pickedColor(.accentColor, current: .rgb(0x123456))
            == TrailColorConversion.trailColor(from: .accentColor))
        #expect(TrailColorConversion.trailColor(from: .accentColor) != .accent)
    }
}
