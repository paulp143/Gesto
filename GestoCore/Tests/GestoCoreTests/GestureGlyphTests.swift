import Testing
@testable import GestoCore

@Suite("Gesture glyph (issue #305)")
struct GestureGlyphTests {
    private static let side = 34.0
    private static let padding = 2.0
    private static let lineWidth = 3.0
    private static let headLength = 8.0

    private static func glyph(_ gesture: Gesture, side: Double = side) -> GestureGlyph? {
        GestureGlyph(gesture, side: side, padding: padding, lineWidth: lineWidth, headLength: headLength)
    }

    /// Every gesture with one or two directions, without equal neighbours (4 + 12 = 16).
    private static var allShortGestures: [Gesture] {
        var gestures = Direction.allCases.map { Gesture($0) }
        for first in Direction.allCases {
            for second in Direction.allCases where first != second {
                gestures.append(Gesture(first, second))
            }
        }
        return gestures
    }

    @Test func nilForEmptyAndLongGestures() {
        #expect(Self.glyph(.empty) == nil)
        #expect(Self.glyph(Gesture(.up, .left, .down)) == nil)
        #expect(Self.glyph(Gesture(.up), side: 10) == nil)
    }

    @Test func upLeftIsAnL() throws {
        let glyph = try #require(Self.glyph(Gesture(.up, .left)))
        // Start, corner, line end: the corner lies above the start and in the row of the tip.
        #expect(glyph.line.count == 3)
        #expect(glyph.line[1].x == glyph.line[0].x)
        #expect(glyph.line[1].y < glyph.line[0].y)
        #expect(glyph.line[1].y == glyph.tip.y)
        #expect(glyph.line[0].x > glyph.tip.x)
        #expect(glyph.line[0].y > glyph.tip.y)
        #expect(glyph.baseLeft.x > glyph.tip.x)
        #expect(glyph.baseLeft.x == glyph.baseRight.x)
    }

    @Test func upDownHasAJog() throws {
        let glyph = try #require(Self.glyph(Gesture(.up, .down)))
        // Start, end of the up stroke, jog to the right, line end: the jog is the third point.
        #expect(glyph.line.count == 4)
        #expect(glyph.line[2].x > glyph.line[0].x)
        #expect(glyph.baseLeft.y < glyph.tip.y)
    }

    @Test func everythingFitsTheBox() throws {
        for gesture in Self.allShortGestures {
            let glyph = try #require(Self.glyph(gesture), "\(gesture)")
            let points = glyph.line + [glyph.tip, glyph.baseLeft, glyph.baseRight].map {
                GestureGlyph.Point(x: $0.x, y: $0.y)
            }
            for point in points {
                #expect((0...Self.side).contains(point.x), "\(gesture)")
                #expect((0...Self.side).contains(point.y), "\(gesture)")
            }
        }
    }

    @Test func allSixteenGlyphsDiffer() throws {
        let glyphs = try Self.allShortGestures.map { try #require(Self.glyph($0)) }
        #expect(glyphs.count == 16)
        #expect(Set(glyphs.map { "\($0)" }).count == 16)
    }

    @Test func singleDirectionPointsThatWay() throws {
        let glyph = try #require(Self.glyph(Gesture(.right)))
        #expect(glyph.tip.x > glyph.line[0].x)
        #expect(glyph.tip.y == glyph.line[0].y)
    }
}
