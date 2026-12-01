import Foundation
import Testing
@testable import GestoCore

@Suite("Overlay position, preset and trail style (issue #177)")
struct OverlayPositionTests {
    private func decodePosition(_ json: String) throws -> OverlayPosition {
        try JSONDecoder().decode(LossyOverlayPosition.self, from: Data(json.utf8)).value
    }

    private func decodeStyle(_ json: String) throws -> TrailStyle {
        try JSONDecoder().decode(LossyTrailStyle.self, from: Data(json.utf8)).value
    }

    // MARK: RelativePoint

    @Test func relativePointClamps() {
        let point = RelativePoint(x: -5, y: 1200)
        #expect(point.x == 0)
        #expect(point.y == 1000)
    }

    // MARK: Presets

    @Test func presetPositions() {
        #expect(OverlayPreset.bottomCenter.position == .screen(RelativePoint(x: 500, y: 1000)))
        #expect(OverlayPreset.center.position == .screen(RelativePoint(x: 500, y: 500)))
        #expect(OverlayPreset.topCenter.position == .screen(RelativePoint(x: 500, y: 0)))
        #expect(OverlayPreset.topLeft.position == .screen(RelativePoint(x: 0, y: 0)))
        #expect(OverlayPreset.topRight.position == .screen(RelativePoint(x: 1000, y: 0)))
        #expect(OverlayPreset.bottomLeft.position == .screen(RelativePoint(x: 0, y: 1000)))
        #expect(OverlayPreset.bottomRight.position == .screen(RelativePoint(x: 1000, y: 1000)))
        #expect(OverlayPreset.pointer.position == .pointer)
        #expect(OverlayPosition.bottomCenter == OverlayPreset.bottomCenter.position)
    }

    @Test func matchingRoundTripsEveryPreset() {
        for preset in OverlayPreset.allCases {
            #expect(OverlayPreset.matching(preset.position) == preset)
        }
    }

    @Test func matchingCustomPositionIsNil() {
        #expect(OverlayPreset.matching(.screen(RelativePoint(x: 333, y: 777))) == nil)
    }

    // MARK: Trail colour

    @Test func hexParsesMixedCase() {
        #expect(TrailColor(hex: "#3584e4") == .rgb(0x3584E4))
        #expect(TrailColor(hex: "#3584E4") == .rgb(0x3584E4))
    }

    @Test func hexRejectsInvalid() {
        #expect(TrailColor(hex: "3584E4") == nil)
        #expect(TrailColor(hex: "#12345") == nil)
        #expect(TrailColor(hex: "#GGGGGG") == nil)
        #expect(TrailColor(hex: "") == nil)
    }

    @Test func hexStringIsUppercaseAndPadded() {
        #expect(TrailColor.rgb(masking: 0x00000A).hexString == "#00000A")
        #expect(TrailColor.rgb(0x3584E4).hexString == "#3584E4")
    }

    @Test func rgbMaskingDropsHighBits() {
        #expect(TrailColor.rgb(masking: 0xFF123456) == .rgb(0x123456))
    }

    @Test func accentHasNoHex() {
        #expect(TrailColor.accent.hexString == nil)
    }

    // MARK: Trail style

    @Test func trailWidthClamps() {
        #expect(TrailStyle(width: 0).width == 1)
        #expect(TrailStyle(width: 99).width == 12)
        #expect(TrailStyle().width == 4)
        #expect(TrailStyle.default.color == .accent)
    }

    // MARK: Lossy decoding

    @Test func lossyPositionDecodes() throws {
        #expect(try decodePosition(#"{"mode":"pointer"}"#) == .pointer)
        #expect(try decodePosition(#"{"mode":"screen","x":250,"y":100}"#) == .screen(RelativePoint(x: 250, y: 100)))
        // A non-number component takes its default part (x 500, y 1000), the other stays.
        #expect(try decodePosition(#"{"mode":"screen","x":"a","y":300}"#) == .screen(RelativePoint(x: 500, y: 300)))
        #expect(try decodePosition(#"{"mode":"screen","x":100}"#) == .screen(RelativePoint(x: 100, y: 1000)))
        // Rounded, then clamped.
        #expect(try decodePosition(#"{"mode":"screen","x":1500,"y":12.6}"#) == .screen(RelativePoint(x: 1000, y: 13)))
        // Unknown or missing mode and non-objects take the default.
        #expect(try decodePosition(#"{"mode":"foo"}"#) == .bottomCenter)
        #expect(try decodePosition(#"{"x":1,"y":2}"#) == .bottomCenter)
        #expect(try decodePosition(#""text""#) == .bottomCenter)
        #expect(try decodePosition("5") == .bottomCenter)
    }

    @Test func lossyTrailStyleDecodes() throws {
        #expect(try decodeStyle(##"{"width":99,"color":"#zzzzzz"}"##) == TrailStyle(width: 12, color: .accent))
        #expect(try decodeStyle(##"{"width":"x","color":"#FF0000"}"##) == TrailStyle(width: 4, color: .rgb(0xFF0000)))
        #expect(try decodeStyle(#"{"width":7,"color":"accent"}"#) == TrailStyle(width: 7, color: .accent))
        #expect(try decodeStyle(#"{"width":0}"#) == TrailStyle(width: 1, color: .accent))
        #expect(try decodeStyle("[1,2]") == .default)
    }

    // MARK: Encoding

    @Test func encodedPositionRoundTrips() throws {
        let positions: [OverlayPosition] = [.pointer, .bottomCenter, .screen(RelativePoint(x: 250, y: 100))]
        for position in positions {
            let data = try JSONEncoder().encode(EncodedOverlayPosition(position))
            #expect(try JSONDecoder().decode(LossyOverlayPosition.self, from: data).value == position)
        }
    }

    @Test func encodedPositionUsesDocumentedKeys() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let pointer = try encoder.encode(EncodedOverlayPosition(.pointer))
        #expect(String(decoding: pointer, as: UTF8.self) == #"{"mode":"pointer"}"#)
        let screen = try encoder.encode(EncodedOverlayPosition(.screen(RelativePoint(x: 250, y: 100))))
        #expect(String(decoding: screen, as: UTF8.self) == #"{"mode":"screen","x":250,"y":100}"#)
    }

    @Test func encodedTrailStyleRoundTrips() throws {
        let styles = [TrailStyle.default, TrailStyle(width: 7, color: .rgb(0xFF8800))]
        for style in styles {
            let data = try JSONEncoder().encode(EncodedTrailStyle(style))
            #expect(try JSONDecoder().decode(LossyTrailStyle.self, from: data).value == style)
        }
    }

    @Test func encodedTrailStyleUsesDocumentedKeys() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(EncodedTrailStyle(TrailStyle(width: 7, color: .rgb(0xFF8800))))
        #expect(String(decoding: data, as: UTF8.self) == ##"{"color":"#FF8800","width":7}"##)
        let accent = try encoder.encode(EncodedTrailStyle(.default))
        #expect(String(decoding: accent, as: UTF8.self) == #"{"color":"accent","width":4}"#)
    }

    // MARK: Hostile numbers (issue #177 launch review)

    @Test func hugeNumbersAreClampedAndNeverTrap() throws {
        // A hand-edited settings file must not crash the app: Int(1e300) would trap without the clamp.
        #expect(try decodePosition(#"{"mode":"screen","x":1e300,"y":-1e300}"#) == .screen(RelativePoint(x: 1000, y: 0)))
        #expect(try decodeStyle(#"{"width":1e300,"color":"accent"}"#) == TrailStyle(width: 12, color: .accent))
        #expect(try decodeStyle(#"{"width":-1e300,"color":"accent"}"#) == TrailStyle(width: 1, color: .accent))
    }
}
